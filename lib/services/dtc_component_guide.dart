/// إرشاد محلي مختصر لكل عائلة أكواد: المكوّن **المشتبه به**، السبب المرجّح،
/// خطوة التحقق الأولى، والإصلاح المشروط — يعمل بلا شبكة وبلا Gemini.
///
/// القاعدة: خطوة التحقق تسبق الإصلاح دائماً، والاستبدال لا يُذكر إلا مشروطاً
/// بتأكيد العطل. الجدول مقصور على أكواد SAE J2012 العامة؛ كود خاص بالصانع أو
/// غير معروف لا يأخذ مكوّناً مخترعاً بل خطوة تحقق عامة. لا أرقام قطع ولا أسعار.
library;

import '../models/fault_insight.dart';
import 'dtc_classifier.dart';

/// نص بلغتين.
typedef GuideText = ({String ar, String en});

class DtcGuide {
  const DtcGuide({
    this.title,
    this.components = const <GuideText>[],
    this.cause,
    required this.nextKind,
    required this.next,
    this.repairKind = FaultActionKind.repair,
    this.repair,
    this.replace,
  });

  final GuideText? title;
  final List<GuideText> components;
  final GuideText? cause;
  final FaultActionKind nextKind;
  final GuideText next;
  final FaultActionKind repairKind;
  final GuideText? repair;

  /// شرط الاستبدال (دائماً بصيغة «إذا أكد الفحص…»).
  final GuideText? replace;
}

class _Family {
  _Family(String pattern, this.guide) : pattern = RegExp(pattern);
  final RegExp pattern;
  final DtcGuide guide;
}

class DtcComponentGuide {
  const DtcComponentGuide._();

  /// إرشاد الكود، أو null إن لم يكن له تعريف عام موثوق.
  static DtcGuide? lookup(String code) {
    final value = code.trim().toUpperCase();
    if (isManufacturerSpecificDtc(value)) return null;
    for (final family in _families) {
      if (family.pattern.hasMatch(value)) return family.guide;
    }
    return null;
  }

  /// خطوة التحقق حين لا تكفي الأدلة لتسمية مكوّن.
  static DtcGuide fallback(String code) {
    final value = code.trim().toUpperCase();
    if (isManufacturerSpecificDtc(value)) return _manufacturer;
    return switch (value.isEmpty ? '' : value[0]) {
      'C' => _chassis,
      'B' => _body,
      'U' => _network,
      _ => _unknown,
    };
  }

  static const DtcGuide _manufacturer = DtcGuide(
    nextKind: FaultActionKind.professional,
    next: (
      ar: 'اطلب قراءة تعريف الكود من جهاز فحص الشركة الصانعة قبل أي إصلاح.',
      en: 'Have the code read with the manufacturer\'s scan tool before any '
          'repair.',
    ),
  );

  static const DtcGuide _unknown = DtcGuide(
    nextKind: FaultActionKind.inspect,
    next: (
      ar: 'أعد الفحص بعد تشغيل قصير؛ وإن بقي الكود فاطلب فحصاً مختصاً.',
      en: 'Rescan after a short drive; if the code stays, have it inspected.',
    ),
  );

  static const DtcGuide _chassis = DtcGuide(
    nextKind: FaultActionKind.professional,
    next: (
      ar: 'اطلب فحص المكابح والتوجيه لدى مختص قبل الرحلات الطويلة.',
      en: 'Have the brakes and steering checked before any long trip.',
    ),
  );

  static const DtcGuide _body = DtcGuide(
    nextKind: FaultActionKind.wiring,
    next: (
      ar: 'افحص الفيوز وتوصيلات الوحدة المتأثرة أولاً.',
      en: 'Check the fuse and connectors of the affected module first.',
    ),
  );

  static const DtcGuide _network = DtcGuide(
    title: (
      ar: 'عطل اتصال بين وحدات التحكم',
      en: 'Communication fault between modules',
    ),
    components: [(ar: 'توصيلات شبكة CAN', en: 'CAN network wiring')],
    nextKind: FaultActionKind.powerSupply,
    next: (
      ar: 'افحص جهد البطارية والفيوز والتأريض، ثم توصيلات الوحدة.',
      en: 'Check battery voltage, fuses and grounds, then the module wiring.',
    ),
    repair: (
      ar: 'أصلح الوصلة أو التأريض المتضرر.',
      en: 'Repair the damaged connection or ground.',
    ),
    replace: (
      ar: 'تُستبدل الوحدة فقط إذا ثبتت سلامة التغذية والأسلاك.',
      en: 'Replace the module only if power and wiring test good.',
    ),
  );

  static const DtcGuide _misfire = DtcGuide(
    title: (ar: 'اشتعال خاطئ في المحرك', en: 'Engine misfire'),
    components: [
      (ar: 'شمعات الإشعال (البوجيهات)', en: 'Spark plugs'),
      (ar: 'ملف الإشعال', en: 'Ignition coil'),
    ],
    cause: (
      ar: 'ضعف الشرارة في أسطوانة أو أكثر',
      en: 'Weak spark in one or more cylinders',
    ),
    nextKind: FaultActionKind.inspect,
    next: (
      ar: 'افحص البوجيهات، وانقل ملف الإشعال إلى أسطوانة أخرى وراقب هل '
          'ينتقل العطل معه.',
      en: 'Inspect the plugs and move the coil to another cylinder to see if '
          'the misfire follows it.',
    ),
    replace: (
      ar: 'يُستبدل الملف فقط إذا انتقل العطل معه، والبوجيه فقط إذا ظهر تآكله.',
      en: 'Replace the coil only if the misfire follows it, a plug only if it '
          'is worn.',
    ),
  );

  static const DtcGuide _lean = DtcGuide(
    title: (ar: 'خليط الوقود فقير', en: 'Fuel mixture too lean'),
    components: [
      (ar: 'خراطيم ومجرى سحب الهواء', en: 'Intake hoses and ducting'),
      (ar: 'حساس تدفق الهواء (MAF)', en: 'Mass air flow (MAF) sensor'),
    ],
    cause: (
      ar: 'تسريب هواء بعد حساس MAF أو ضعف ضغط الوقود',
      en: 'Air leak after the MAF sensor, or low fuel pressure',
    ),
    nextKind: FaultActionKind.leak,
    next: (
      ar: 'ابحث عن تسريب هواء في خراطيم السحب والتفريغ.',
      en: 'Look for an air leak in the intake and vacuum hoses.',
    ),
    repairKind: FaultActionKind.clean,
    repair: (
      ar: 'أصلح التسريب؛ وإن كان حساس MAF متسخاً فنظّفه بمنظّفه المخصص.',
      en: 'Fix the leak; if the MAF sensor is dirty, clean it with MAF cleaner.',
    ),
    replace: (
      ar: 'يُستبدل حساس MAF فقط إذا بقيت قراءته خاطئة بعد التنظيف.',
      en: 'Replace the MAF sensor only if it still reads wrong after cleaning.',
    ),
  );

  static const DtcGuide _rich = DtcGuide(
    title: (ar: 'خليط الوقود غني', en: 'Fuel mixture too rich'),
    components: [
      (ar: 'حساس تدفق الهواء (MAF)', en: 'Mass air flow (MAF) sensor'),
      (ar: 'البخاخات أو ضغط الوقود', en: 'Injectors or fuel pressure'),
    ],
    cause: (
      ar: 'قراءة هواء خاطئة أو وقود زائد',
      en: 'Wrong air reading or excess fuel',
    ),
    nextKind: FaultActionKind.inspect,
    next: (
      ar: 'افحص فلتر الهواء وقراءة حساس MAF، ثم قِس ضغط الوقود.',
      en: 'Check the air filter and MAF reading, then measure fuel pressure.',
    ),
    repairKind: FaultActionKind.clean,
    repair: (
      ar: 'نظّف حساس MAF بمنظّفه المخصص إن كان متسخاً.',
      en: 'Clean the MAF sensor with MAF cleaner if it is dirty.',
    ),
    replace: (
      ar: 'يُستبدل أي حساس أو بخاخ فقط بعد أن يفشل في الاختبار.',
      en: 'Replace a sensor or injector only after it fails a test.',
    ),
  );

  static const DtcGuide _o2 = DtcGuide(
    title: (
      ar: 'عطل في دائرة حساس الأكسجين',
      en: 'Oxygen sensor circuit fault'
    ),
    components: [
      (ar: 'حساس الأكسجين', en: 'Oxygen sensor'),
      (ar: 'توصيلات الحساس', en: 'Sensor wiring'),
    ],
    cause: (
      ar: 'وصلة متضررة أو حساس متقادم',
      en: 'Damaged wiring or an aged sensor',
    ),
    nextKind: FaultActionKind.wiring,
    next: (
      ar: 'افحص وصلة الحساس وأسلاكه، وابحث عن تسريب في العادم قبله.',
      en: 'Check the sensor connector and wiring, and look for an exhaust leak '
          'ahead of it.',
    ),
    repair: (ar: 'أصلح السلك أو الوصلة.', en: 'Repair the wire or connector.'),
    replace: (
      ar: 'يُستبدل الحساس فقط إذا كانت أسلاكه سليمة وإشارته خاطئة.',
      en: 'Replace the sensor only if its wiring is good and its signal is '
          'wrong.',
    ),
  );

  static const DtcGuide _catalyst = DtcGuide(
    title: (
      ar: 'كفاءة المحوّل الحفاز منخفضة',
      en: 'Catalytic converter efficiency low',
    ),
    components: [
      (ar: 'المحوّل الحفاز', en: 'Catalytic converter'),
      (ar: 'حساس الأكسجين الخلفي', en: 'Downstream oxygen sensor'),
    ],
    cause: (
      ar: 'تراجع المحوّل، أو قراءة خاطئة من حساس الأكسجين',
      en: 'Worn converter, or a wrong oxygen sensor reading',
    ),
    nextKind: FaultActionKind.leak,
    next: (
      ar: 'افحص تسريب العادم وقارن إشارة حساسي الأكسجين قبل الحكم على المحوّل.',
      en: 'Check for exhaust leaks and compare both oxygen sensors before '
          'blaming the converter.',
    ),
    repair: (
      ar: 'عالج أي اشتعال خاطئ أو خلل في الخليط أولاً.',
      en: 'Fix any misfire or mixture fault first.',
    ),
    replace: (
      ar: 'يُستبدل المحوّل فقط بعد استبعاد التسريب والحساسات.',
      en: 'Replace the converter only after ruling out leaks and sensors.',
    ),
  );

  static const DtcGuide _evap = DtcGuide(
    title: (
      ar: 'تسريب في نظام أبخرة الوقود (EVAP)',
      en: 'Fuel vapour (EVAP) system fault',
    ),
    components: [
      (ar: 'غطاء خزان الوقود', en: 'Fuel cap'),
      (ar: 'خراطيم وصمام EVAP', en: 'EVAP hoses and valve'),
    ],
    cause: (
      ar: 'غطاء وقود غير محكم أو تسريب في الخراطيم',
      en: 'Loose fuel cap or a leaking hose',
    ),
    nextKind: FaultActionKind.inspect,
    next: (
      ar: 'أحكم غطاء الوقود وافحص حلقته، ثم راقب عودة الكود.',
      en: 'Tighten the fuel cap, check its seal, then see if the code returns.',
    ),
    repair: (
      ar: 'إن عاد الكود فاطلب اختبار دخان وأصلح موضع التسريب.',
      en: 'If it returns, run a smoke test and fix the leak found.',
    ),
  );

  static DtcGuide _circuit(
    GuideText title,
    GuideText component, {
    GuideText? next,
    GuideText? cause,
  }) =>
      DtcGuide(
        title: title,
        components: [
          component,
          (ar: 'أسلاكه ووصلته', en: 'Its wiring and connector'),
        ],
        cause: cause ??
            (
              ar: 'وصلة أو سلك متضرر، أو خلل في الحساس نفسه',
              en: 'Damaged wiring or connector, or the sensor itself',
            ),
        nextKind: FaultActionKind.wiring,
        next: next ??
            (
              ar: 'افحص الوصلة والأسلاك، ثم اختبر إشارة الحساس.',
              en: 'Check the connector and wiring, then test the sensor signal.',
            ),
        repair: (
          ar: 'أصلح السلك أو الوصلة المتضررة.',
          en: 'Repair the damaged wire or connector.',
        ),
        replace: (
          ar: 'يُستبدل الحساس فقط إذا فشل في الاختبار وأسلاكه سليمة.',
          en: 'Replace the sensor only if it fails the test with good wiring.',
        ),
      );

  static const GuideText _transProfessional = (
    ar: 'افحص مستوى زيت ناقل الحركة وحالته، ثم اطلب فحصاً مختصاً.',
    en: 'Check the transmission fluid level and condition, then have it '
        'inspected.',
  );

  /// الترتيب مهم: الأدق أولاً.
  static final List<_Family> _families = <_Family>[
    _Family(r'^P03(0\d|1[0-2])$', _misfire),
    _Family(r'^P017[14]$', _lean),
    _Family(r'^P017[25]$', _rich),
    _Family(
        r'^P010[0-4]$',
        _circuit(
          (
            ar: 'عطل في حساس تدفق الهواء (MAF)',
            en: 'Mass air flow (MAF) sensor fault'
          ),
          (ar: 'حساس تدفق الهواء (MAF)', en: 'Mass air flow (MAF) sensor'),
          next: (
            ar: 'افحص الوصلة وفلتر الهواء، ونظّف الحساس بمنظّفه المخصص إن اتسخ.',
            en: 'Check the connector and air filter; clean the sensor with MAF '
                'cleaner if dirty.',
          ),
        )),
    _Family(
        r'^P010[5-9]$',
        _circuit(
          (
            ar: 'عطل في حساس ضغط السحب (MAP)',
            en: 'Manifold pressure (MAP) sensor fault'
          ),
          (ar: 'حساس ضغط السحب (MAP)', en: 'Manifold pressure (MAP) sensor'),
        )),
    _Family(
        r'^P011[0-4]$',
        _circuit(
          (
            ar: 'عطل في حساس حرارة هواء السحب',
            en: 'Intake air temperature sensor fault'
          ),
          (ar: 'حساس حرارة هواء السحب', en: 'Intake air temperature sensor'),
        )),
    _Family(
        r'^P011[5-9]$',
        _circuit(
          (
            ar: 'عطل في حساس حرارة سائل التبريد',
            en: 'Coolant temperature sensor fault'
          ),
          (ar: 'حساس حرارة سائل التبريد', en: 'Coolant temperature sensor'),
          next: (
            ar: 'تأكد من مستوى سائل التبريد والمحرك بارد، ثم افحص وصلة الحساس.',
            en: 'Check the coolant level with the engine cold, then the sensor '
                'connector.',
          ),
        )),
    _Family(
      r'^P0128$',
      const DtcGuide(
        title: (
          ar: 'المحرك لا يصل إلى حرارته الطبيعية',
          en: 'Engine not reaching normal temperature',
        ),
        components: [
          (ar: 'منظّم الحرارة (الثرموستات)', en: 'Thermostat'),
        ],
        cause: (
          ar: 'منظّم حرارة عالق مفتوحاً',
          en: 'Thermostat stuck open',
        ),
        nextKind: FaultActionKind.inspect,
        next: (
          ar: 'تأكد من مستوى سائل التبريد، ثم راقب سرعة ارتفاع الحرارة بعد '
              'التشغيل.',
          en: 'Check the coolant level, then watch how fast it warms up.',
        ),
        replace: (
          ar: 'يُستبدل المنظّم فقط إذا أكد الفحص أنه عالق.',
          en: 'Replace the thermostat only if testing confirms it is stuck.',
        ),
      ),
    ),
    _Family(
      r'^P0217$',
      const DtcGuide(
        title: (ar: 'ارتفاع حرارة المحرك', en: 'Engine overheating'),
        components: [
          (ar: 'نظام التبريد', en: 'Cooling system'),
          (ar: 'مروحة التبريد', en: 'Cooling fan'),
        ],
        cause: (
          ar: 'نقص سائل التبريد أو توقف المروحة أو المضخة',
          en: 'Low coolant, or a failed fan or pump',
        ),
        nextKind: FaultActionKind.stopDriving,
        next: (
          ar: 'أوقف المركبة بأمان وأطفئ المحرك، وبعد أن يبرد افحص مستوى السائل '
              'والمروحة.',
          en: 'Stop safely and switch off; once cool, check the coolant level '
              'and fan.',
        ),
        repair: (
          ar: 'أصلح التسريب أو المروحة قبل القيادة.',
          en: 'Repair the leak or fan before driving.',
        ),
      ),
    ),
    _Family(
      r'^P0218$',
      const DtcGuide(
        title: (
          ar: 'ارتفاع حرارة ناقل الحركة',
          en: 'Transmission overheating',
        ),
        components: [
          (ar: 'زيت ناقل الحركة ومبرّده', en: 'Transmission fluid and cooler'),
        ],
        nextKind: FaultActionKind.stopDriving,
        next: (
          ar: 'أوقف المركبة بأمان ودعها تبرد، ثم افحص مستوى زيت الناقل.',
          en: 'Stop safely and let it cool, then check the transmission fluid.',
        ),
      ),
    ),
    _Family(
        r'^P01(2[0-4])$|^P02(2[0-9])$',
        _circuit(
          (
            ar: 'عطل في حساس موضع الخانق/الدواسة',
            en: 'Throttle/pedal position sensor fault'
          ),
          (
            ar: 'حساس موضع الخانق أو الدواسة',
            en: 'Throttle or pedal position sensor'
          ),
        )),
    _Family(r'^P01(3[0-9]|4[0-9]|5[0-9]|6[0-7])$', _o2),
    _Family(
      r'^P0087$|^P0088$',
      const DtcGuide(
        title: (ar: 'ضغط الوقود خارج الحد', en: 'Fuel pressure out of range'),
        components: [
          (ar: 'مضخة وفلتر الوقود', en: 'Fuel pump and filter'),
          (
            ar: 'منظّم أو حساس ضغط الوقود',
            en: 'Fuel pressure regulator or sensor'
          ),
        ],
        nextKind: FaultActionKind.test,
        next: (
          ar: 'قِس ضغط الوقود الفعلي لدى مختص قبل تغيير أي قطعة.',
          en: 'Have the actual fuel pressure measured before changing parts.',
        ),
        replace: (
          ar: 'تُستبدل المضخة أو المنظّم فقط إذا أكد القياس العطل.',
          en: 'Replace the pump or regulator only if the test confirms it.',
        ),
      ),
    ),
    _Family(
        r'^P02(0[0-9]|1[0-2])$',
        _circuit(
          (ar: 'عطل في دائرة بخاخ الوقود', en: 'Fuel injector circuit fault'),
          (ar: 'بخاخ الوقود', en: 'Fuel injector'),
        )),
    _Family(
        r'^P03(2[5-9]|3[0-4])$',
        _circuit(
          (ar: 'عطل في حساس الطرق', en: 'Knock sensor fault'),
          (ar: 'حساس الطرق', en: 'Knock sensor'),
        )),
    _Family(
        r'^P033[5-9]$',
        _circuit(
          (
            ar: 'عطل في حساس عمود المرفق',
            en: 'Crankshaft position sensor fault'
          ),
          (ar: 'حساس عمود المرفق', en: 'Crankshaft position sensor'),
        )),
    _Family(
        r'^P034[0-9]$',
        _circuit(
          (
            ar: 'عطل في حساس عمود الكامات',
            en: 'Camshaft position sensor fault'
          ),
          (ar: 'حساس عمود الكامات', en: 'Camshaft position sensor'),
        )),
    _Family(
      r'^P040[0-9]$',
      const DtcGuide(
        title: (
          ar: 'عطل في إعادة تدوير العادم (EGR)',
          en: 'Exhaust gas recirculation (EGR) fault',
        ),
        components: [(ar: 'صمام EGR', en: 'EGR valve')],
        cause: (
          ar: 'ترسبات كربون أو صمام لا يتحرك',
          en: 'Carbon deposits or a sticking valve',
        ),
        nextKind: FaultActionKind.inspect,
        next: (
          ar: 'افحص حركة الصمام ووصلته وترسبات الكربون.',
          en: 'Check the valve movement, its connector and carbon deposits.',
        ),
        repairKind: FaultActionKind.clean,
        repair: (
          ar: 'نظّف ترسبات الكربون إن وُجدت.',
          en: 'Clean any carbon deposits found.',
        ),
        replace: (
          ar: 'يُستبدل الصمام فقط إذا بقي لا يعمل بعد التنظيف.',
          en: 'Replace the valve only if it still fails after cleaning.',
        ),
      ),
    ),
    _Family(r'^P04[23]0$', _catalyst),
    _Family(r'^P04(4[0-9]|5[0-9])$', _evap),
    _Family(
        r'^P048[0-5]$',
        _circuit(
          (ar: 'عطل في دائرة مروحة التبريد', en: 'Cooling fan circuit fault'),
          (ar: 'مروحة التبريد ومرحّلها', en: 'Cooling fan and its relay'),
          cause: (
            ar: 'فيوز أو مرحّل أو سلك متضرر',
            en: 'A failed fuse, relay or wire',
          ),
          next: (
            ar: 'افحص فيوز ومرحّل المروحة وتوصيلاتها، وراقب حرارة المحرك.',
            en: 'Check the fan fuse, relay and wiring, and watch engine '
                'temperature.',
          ),
        )),
    _Family(
        r'^P050[0-3]$',
        _circuit(
          (ar: 'عطل في حساس سرعة المركبة', en: 'Vehicle speed sensor fault'),
          (ar: 'حساس سرعة المركبة', en: 'Vehicle speed sensor'),
        )),
    _Family(
      r'^P050[5-7]$',
      const DtcGuide(
        title: (ar: 'سرعة الخمول غير مستقرة', en: 'Unstable idle speed'),
        components: [
          (ar: 'بوابة الخانق', en: 'Throttle body'),
          (ar: 'خراطيم التفريغ', en: 'Vacuum hoses'),
        ],
        cause: (
          ar: 'ترسبات في بوابة الخانق أو تسريب هواء',
          en: 'Throttle body deposits or an air leak',
        ),
        nextKind: FaultActionKind.leak,
        next: (
          ar: 'ابحث عن تسريب هواء، وافحص نظافة بوابة الخانق.',
          en: 'Look for an air leak and check the throttle body for deposits.',
        ),
        repairKind: FaultActionKind.clean,
        repair: (
          ar: 'نظّف بوابة الخانق إن كانت متسخة.',
          en: 'Clean the throttle body if it is dirty.',
        ),
      ),
    ),
    _Family(
      r'^P0524$',
      const DtcGuide(
        title: (
          ar: 'ضغط زيت المحرك منخفض جداً',
          en: 'Engine oil pressure too low',
        ),
        components: [(ar: 'نظام تزييت المحرك', en: 'Engine lubrication')],
        cause: (
          ar: 'نقص الزيت أو ضعف مضخته',
          en: 'Low oil level or a weak oil pump',
        ),
        nextKind: FaultActionKind.stopDriving,
        next: (
          ar: 'أطفئ المحرك فوراً بأمان وافحص مستوى الزيت، ولا تشغّله قبل الفحص.',
          en: 'Switch off safely now, check the oil level, and do not restart '
              'before inspection.',
        ),
      ),
    ),
    _Family(
        r'^P052[0-3]$',
        _circuit(
          (
            ar: 'عطل في دائرة حساس ضغط الزيت',
            en: 'Oil pressure sensor circuit fault'
          ),
          (ar: 'حساس ضغط الزيت', en: 'Oil pressure sensor'),
          next: (
            ar: 'افحص مستوى الزيت أولاً، ثم وصلة الحساس وأسلاكه.',
            en: 'Check the oil level first, then the sensor connector and '
                'wiring.',
          ),
        )),
    _Family(
      r'^P056[0-3]$',
      const DtcGuide(
        title: (ar: 'جهد النظام خارج الحد', en: 'System voltage out of range'),
        components: [
          (ar: 'البطارية وأقطابها', en: 'Battery and terminals'),
          (ar: 'المولّد (الدينمو)', en: 'Alternator'),
        ],
        cause: (
          ar: 'خلل في الشحن أو توصيل رديء',
          en: 'Charging fault or a poor connection',
        ),
        nextKind: FaultActionKind.powerSupply,
        next: (
          ar: 'قِس جهد البطارية والمحرك مطفأ ثم يعمل، وافحص الأقطاب والتأريض.',
          en: 'Measure battery voltage engine off and running; check terminals '
              'and ground.',
        ),
        repairKind: FaultActionKind.clean,
        repair: (
          ar: 'نظّف الأقطاب المتآكلة وأحكم ربطها.',
          en: 'Clean corroded terminals and tighten them.',
        ),
        replace: (
          ar: 'تُستبدل البطارية أو المولّد فقط إذا فشل في الاختبار.',
          en: 'Replace the battery or alternator only if it fails a test.',
        ),
      ),
    ),
    _Family(
      r'^P060[0-9A-F]$',
      const DtcGuide(
        title: (
          ar: 'عطل في وحدة التحكم بالمحرك',
          en: 'Engine control module fault',
        ),
        components: [
          (ar: 'تغذية وتأريض وحدة التحكم', en: 'Module power and ground'),
        ],
        nextKind: FaultActionKind.powerSupply,
        next: (
          ar: 'افحص جهد البطارية وتأريض الوحدة، ثم اطلب فحصاً مختصاً.',
          en: 'Check battery voltage and the module ground, then have it '
              'inspected.',
        ),
        replace: (
          ar: 'لا تُستبدل الوحدة قبل استبعاد التغذية والأسلاك.',
          en: 'Do not replace the module before ruling out power and wiring.',
        ),
      ),
    ),
    _Family(
      r'^P07',
      const DtcGuide(
        title: (ar: 'عطل في ناقل الحركة', en: 'Transmission fault'),
        components: [(ar: 'ناقل الحركة', en: 'Transmission')],
        nextKind: FaultActionKind.inspect,
        next: _transProfessional,
        replace: (
          ar: 'لا تُستبدل أي قطعة قبل فحص الزيت والأسلاك.',
          en: 'Do not replace parts before checking the fluid and wiring.',
        ),
      ),
    ),
    _Family(
        r'^C00(3[5-9]|4[0-9]|50)$',
        _circuit(
          (
            ar: 'عطل في حساس سرعة العجلة (ABS)',
            en: 'Wheel speed sensor (ABS) fault'
          ),
          (ar: 'حساس سرعة العجلة', en: 'Wheel speed sensor'),
          next: (
            ar: 'قد بحذر، واطلب فحص وصلة الحساس وأسلاكه عند العجلة.',
            en: 'Drive carefully and have the sensor connector and wiring at '
                'the wheel checked.',
          ),
        )),
    _Family(
      r'^B00[0-9][0-9A-F]$',
      const DtcGuide(
        title: (
          ar: 'عطل في نظام الوسائد الهوائية',
          en: 'Airbag system fault',
        ),
        components: [
          (ar: 'دائرة الوسائد الهوائية (SRS)', en: 'Airbag (SRS) circuit'),
        ],
        nextKind: FaultActionKind.professional,
        next: (
          ar: 'اطلب فحص نظام الوسائد لدى مختص، ولا تفك وصلاته بنفسك.',
          en: 'Have the airbag system inspected; do not unplug it yourself.',
        ),
      ),
    ),
    _Family(r'^U0', _network),
  ];
}
