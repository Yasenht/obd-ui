import 'package:flutter/material.dart';

import '../models/maintenance_plan.dart' show kGenericIntervalsDisclaimer;
import '../theme/app_colors.dart';
import 'app_motion.dart';

// ============================================================
// PageInformationButton + PageInformationSheet
// ============================================================
//
// شرح كل صفحة وسياساتها في زر واحد بالشريط العلوي بدل بطاقات أسفل الصفحة.
// التحذيرات والأخطاء وما يحتاج إجراءً تبقى ظاهرة في صفحاتها.

enum PageInfo {
  trips,
  tripRoute,
  baseline,
  maintenance,
  health,
  notifications,
  monitoring,
  liveData,
  reports,
  sync,
  vehicleSystems,
}

/// قسم في ورقة المعلومات: عنوان ونقاط.
class PageInfoSection {
  const PageInfoSection(this.title, this.items);
  final String title;
  final List<String> items;
}

/// PageOperationPolicyContent — محتوى كل صفحة (عربي/إنجليزي).
abstract final class PageOperationPolicyContent {
  static List<PageInfoSection> of(PageInfo page, {required bool english}) {
    PageInfoSection s(String ar, String en, List<(String, String)> items) =>
        PageInfoSection(english ? en : ar, <String>[
          for (final (a, e) in items) english ? e : a,
        ]);
    return switch (page) {
      PageInfo.trips => [
          s('تسجيل الرحلات', 'Recording trips', const [
            (
              'يبدأ التسجيل تلقائياً عند اتصال الهاتف بالجهاز والمحرك يعمل، '
                  'وينتهي بعد توقف المحرك دقيقة. ما يحدث خارج الاتصال لا '
                  'يُرصد.',
              'Recording starts by itself when the phone is connected to the '
                  'device and the engine is running, and ends one minute '
                  'after the engine stops. Anything outside the connection '
                  'is not seen.'
            ),
            (
              'تنتهي الرحلة فور انقطاع الاتصال بالجهاز، وتُحفظ بما سُجّل '
                  'منها. إن عاد الاتصال والمحرك يعمل تبدأ رحلة جديدة.',
              'The trip ends as soon as the device disconnects, and is saved '
                  'with what was recorded. If it reconnects while the engine '
                  'is running, a new trip starts.'
            ),
            (
              'البرنامج الثابت للجهاز لا يخزّن الرحلات حالياً لاسترجاعها '
                  'لاحقاً من التطبيق.',
              'The device firmware does not store trips for the app to fetch '
                  'later.'
            ),
            (
              'كل رحلة تنتهي تُحتسب مكتملة، حتى لو انقطع الاتصال. تُستثنى '
                  'الرحلات الأقصر من 30 ثانية أو بأقل من 3 قراءات.',
              'Every finished trip counts as complete, even if the connection '
                  'dropped. Trips under 30 seconds or with fewer than 3 '
                  'readings are excluded.'
            ),
          ]),
          s('المسافة والعداد', 'Distance and odometer', const [
            (
              'المسافة محسوبة من تكامل قراءات السرعة وليست من عداد المركبة، '
                  'والفجوات الأطول من 10 ث لا تُحتسب.',
              'Distance is integrated from speed readings, not from the '
                  'odometer. Gaps longer than 10 s are not counted.'
            ),
            (
              'عداد النهاية = عداد البداية + مسافة الرحلة، ما لم تُبلغ '
                  'المركبة عن عدادها مباشرة. لا يُكتب شيء في المركبة.',
              'End odometer = start odometer + trip distance, unless the car '
                  'reports its own. Nothing is written to the car.'
            ),
          ]),
          s('الوقود', 'Fuel', const [
            (
              'الوقود المستهلك يُعرض فقط إن أبلغت وحدة التحكم عن معدل '
                  'الوقود؛ وإلا يُعرض تقدير منخفض الثقة من تدفق الهواء (MAF) '
                  'بافتراض بنزين.',
              'Fuel used is shown only if the car reports its fuel rate. '
                  'Otherwise a low-confidence estimate from air flow (MAF) is '
                  'shown, assuming petrol.'
            ),
            (
              'نسبة الخزان لا تُحوَّل إلى لترات: سعة الخزان غير معروفة، '
                  'والقراءة تتأثر بالميلان وحركة الوقود.',
              'The tank percentage is not converted to liters: the tank size '
                  'is unknown, and slopes and fuel movement affect it.'
            ),
          ]),
          s('مسار الرحلة', 'Trip route', const [
            (
              'الموقع من وحدة GNSS في جهاز Freematics، لا من الهاتف. يُسجَّل '
                  'تلقائياً أثناء الرحلات فقط، ويبقى على هذا الهاتف ولا '
                  'يُرسل إلى الخادم. يمكنك حذف المسارات من أسفل الصفحة.',
              'Location comes from the GNSS unit in the Freematics device, not '
                  'the phone. It is recorded automatically, only during '
                  'trips, stays on this phone and is never sent to the '
                  'server. You can delete routes at the bottom of the page.'
            ),
            (
              'إن لم تتوفر إشارة تُسجَّل الرحلة بلا مسار. حذف رحلة يحذف '
                  'مسارها.',
              'With no signal, the trip is recorded without a route. Deleting '
                  'a trip deletes its route.'
            ),
          ]),
        ],
      PageInfo.tripRoute => [
          s('قراءة المسار', 'Reading the route', const [
            (
              'الخط يصل نقاطاً سجّلها جهاز Freematics فعلاً. حيث انقطع '
                  'الموقع يبقى فراغ: لا يُرسم طريق مفترض.',
              'The line joins points the Freematics device really recorded. '
                  'Where location was lost, a gap is left: no assumed road is '
                  'drawn.'
            ),
            (
              'المسار محفوظ على هذا الهاتف فقط.',
              'The route is stored only on this phone.'
            ),
          ]),
          s('خريطة الشوارع', 'Street map', const [
            (
              'الشوارع اختيارية، وتحتاج إنترنت. عند إظهارها يعرف مزوّد '
                  'الخريطة (OpenStreetMap) المنطقة التي تشاهدها، ولا يصله '
                  'مسارك.',
              'Streets are optional and need internet. When shown, the map '
                  'provider (OpenStreetMap) learns the area you are viewing, '
                  'but does not receive your route.'
            ),
            (
              'بيانات الخريطة © مساهمو OpenStreetMap '
                  '(openstreetmap.org/copyright).',
              'Map data © OpenStreetMap contributors '
                  '(openstreetmap.org/copyright).'
            ),
          ]),
        ],
      PageInfo.baseline => [
          s('ملاحظات مهمة', 'Important notes', const [
            (
              'الانحراف عن خط الأساس ليس عطلاً مؤكداً؛ يلزم فحص فني للتأكيد.',
              'A deviation from the baseline is not a confirmed fault; a '
                  'technical inspection is needed.'
            ),
            (
              'خط الأساس معلوماتي: يُنشئه الخادم ويحفظ نسخه السابقة، '
                  'والتطبيق يجمع القراءات ويرسلها ويعرض النتائج فقط.',
              'The baseline is informational: the server creates it and keeps '
                  'earlier versions; the app collects, sends and shows '
                  'results.'
            ),
            (
              'لا تُقارن قراءات من ظروف تشغيل مختلفة (تشغيل بارد مقابل سير '
                  'ثابت مثلاً).',
              'Readings from different operating conditions are not compared '
                  '(a cold start against steady driving, for example).'
            ),
            (
              'تُستبعد القيم غير المعقولة فيزيائياً، ولا تُعتمد قراءات وقت '
                  'وجود أكواد أعطال مرجعاً سليماً دون تقييم.',
              'Physically implausible values are excluded, and readings taken '
                  'while fault codes are present are not treated as healthy '
                  'without review.'
            ),
            (
              'الإرسال يبدأ نافذة جمع جديدة ولا يستبدل خط الأساس تلقائياً، '
                  'حتى لا يُطبَّع التدهور التدريجي.',
              'Sending starts a new collection window and does not replace '
                  'the baseline automatically, so gradual decline is not '
                  'normalised.'
            ),
          ]),
        ],
      PageInfo.maintenance => [
          s('كيف يُحسب الاستحقاق؟',
              'How is due maintenance calculated?', const [
            (
              'بالمسافة: عداد الاستحقاق = عداد آخر صيانة + الفترة، ويُقارن '
                  'بأحدث قراءة للعداد.',
              'By distance: due odometer = last service odometer + interval, '
                  'compared with the latest odometer reading.'
            ),
            (
              'بالزمن: تاريخ آخر صيانة + عدد الأشهر.',
              'By time: last service date + number of months.'
            ),
            (
              'عند توفر الاثنين تُعتمد الحالة الأقرب للاستحقاق.',
              'When both are available, the one due sooner is used.'
            ),
            (
              '«يقترب موعده»: متبقٍ 500 كم أو 10٪ من الفترة (الأكبر)، أو 14 '
                  'يوماً.',
              '"Upcoming": 500 km or 10% of the interval left (whichever is '
                  'larger), or 14 days.'
            ),
            (
              'التاريخ التقديري يُحسب فقط من متوسط قيادة فعلي (قراءتان على '
                  'الأقل خلال 7 أيام أو أكثر).',
              'The estimated date uses real driving only (at least two '
                  'readings over 7 days or more).'
            ),
            (
              'إن نقصت البيانات يظهر البند بحالة «بيانات غير كافية» مع '
                  'السبب، ولا تُخترع أرقام.',
              'If data is missing, the item shows "insufficient data" with the '
                  'reason; no numbers are invented.'
            ),
          ]),
          s('الفترات المقترحة', 'Suggested intervals', const [
            (
              kGenericIntervalsDisclaimer,
              'Suggested intervals are common starting points, not your '
                  "manufacturer's schedule. Adjust them to the owner's manual "
                  'and driving conditions (high heat, dust, short trips, '
                  'towing).'
            ),
          ]),
        ],
      PageInfo.health => [
          s('مصادر البيانات', 'Data sources', const [
            (
              'ردود ECU عبر OBD-II (أكواد، MIL، جاهزية، قراءات PID).',
              'ECU answers over OBD-II (codes, MIL, readiness, PID readings).'
            ),
            (
              'جهد البطارية من جسر OBD إن ردّ به الجهاز.',
              'Battery voltage from the OBD adapter, if it reports it.'
            ),
            (
              'سجل الصيانة إدخال مستخدم وليس قياساً من المركبة.',
              'Maintenance records are entered by you, not measured.'
            ),
          ]),
          s('الحفظ والخصوصية', 'Storage and privacy', const [
            (
              'سجل الصحة محفوظ محلياً على هذا الجهاز افتراضياً. يمكن حذفه '
                  'نهائياً من قائمة الخيارات أعلى الشاشة.',
              'Health records are stored on this device by default. You can '
                  'delete them permanently from the options menu above.'
            ),
          ]),
        ],
      PageInfo.notifications => [
          s('مصدر التنبيهات', 'Where alerts come from', const [
            (
              'تنبيهات «محلي» تُكتشف على هذا الجهاز من قراءات المحوّل ونتائج '
                  'الفحص وحدود أمان عامة (ليست النطاق الطبيعي الخاص بمركبتك).',
              '"Local" alerts are detected on this device from adapter '
                  'readings, scan results and general safety limits (not your '
                  "vehicle's own normal range)."
            ),
            (
              'تنبيهات «يتطلب تحليل الخادم» تعتمد على تحليل سجل المركبة على '
                  'الخادم.',
              '"Requires server analysis" alerts depend on the server '
                  'analysing the vehicle history.'
            ),
          ]),
        ],
      PageInfo.monitoring => [
          s('ما لا يُراقَب مباشرة', 'Not monitored directly', const [
            (
              'ضغط زيت المحرك وحرارة ناقل الحركة وضغط الإطارات ليست ضمن '
                  'قراءات OBD-II القياسية، لذا لا تُراقَب كقراءات مباشرة. '
                  'تُغطّى بأكواد الأعطال المرتبطة بها (مثل P0524 ضغط الزيت '
                  'وP0218 حرارة ناقل الحركة) حين تبلغ عنها المركبة.',
              'Engine oil pressure, transmission temperature and tire '
                  'pressure are not standard OBD-II readings, so they are not '
                  'monitored directly. Related fault codes (such as P0524 oil '
                  'pressure and P0218 transmission temperature) cover them '
                  'when the car reports them.'
            ),
            (
              'كل قراءة أخرى تُراقب فقط إن أعلنت مركبتك دعمها.',
              'Every other reading is monitored only if your car supports it.'
            ),
          ]),
        ],
      PageInfo.liveData => [
          s('القيم المتاحة', 'Available values', const [
            (
              'تُقرأ فقط القيم التي تعلن المركبة دعمها.',
              'Only values the car says it supports are read.'
            ),
            (
              'ضغط زيت المحرك وحرارة ناقل الحركة وضغط الإطارات ليست ضمن '
                  'قراءات OBD-II القياسية، فتُغطّى بأكواد الأعطال المرتبطة '
                  'بها.',
              'Engine oil pressure, transmission temperature and tire '
                  'pressure are not standard OBD-II readings; related fault '
                  'codes cover them.'
            ),
          ]),
        ],
      PageInfo.reports => [
          s('التقارير', 'Reports', const [
            (
              'تُبنى التقارير من بيانات فعلية مسجّلة فقط. بعد الإنشاء تظهر '
                  'معاينة يمكن منها الطباعة أو المشاركة والحفظ.',
              'Reports use only real recorded data. After creating one, a '
                  'preview lets you print, share or save it.'
            ),
          ]),
        ],
      PageInfo.sync => [
          s('البيانات تبقى على جهازك حتى يقبلها الخادم',
              'Data stays on your device until the server accepts it', const [
            (
              'الرحلات وقراءات العداد ودفعات خط الأساس وجلسات الفحص تُحفظ '
                  'هنا أولاً ثم تُرسل تلقائياً.',
              'Trips, odometer readings, baseline batches and scans are saved '
                  'here first, then sent automatically.'
            ),
            (
              'بعض واجهات الخادم قد لا تكون منشورة بعد؛ عندها تُؤجَّل '
                  'العناصر 24 ساعة دون حذفها.',
              'Some server features may not be available yet; those items wait '
                  '24 hours and are not deleted.'
            ),
          ]),
        ],
      PageInfo.vehicleSystems => [
          s('حالة الأنظمة', 'System status', const [
            (
              'الأنظمة خارج نطاق OBD-II العام (ABS وSRS وغيرها) تظهر «غير '
                  'مدعوم» ما لم تستجب وحدتها فعلاً — وهذا لا يعني أنها سليمة.',
              'Systems outside generic OBD-II (ABS, SRS and others) show '
                  '"unsupported" unless their module really answers. That '
                  'does not mean they are healthy.'
            ),
          ]),
        ],
    };
  }
}

bool _english(BuildContext context) =>
    Localizations.maybeLocaleOf(context)?.languageCode == 'en';

/// PageInformationButton — آخر زر في `AppBar.actions` (يسار الشريط بالعربية).
class PageInformationButton extends StatelessWidget {
  const PageInformationButton({super.key, required this.page, this.extra});

  final PageInfo page;

  /// أقسام تتغير مع بيانات الصفحة (تظهر قبل المحتوى الثابت).
  final List<PageInfoSection> Function()? extra;

  @override
  Widget build(BuildContext context) => IconButton(
        key: ValueKey('page-info:${page.name}'),
        tooltip: _english(context) ? 'About this page' : 'معلومات الصفحة',
        onPressed: () => showPageInformation(context, page, extra: extra),
        icon: const Icon(Icons.info_outline_rounded),
      );
}

/// يفتح ورقة معلومات الصفحة.
Future<void> showPageInformation(
  BuildContext context,
  PageInfo page, {
  List<PageInfoSection> Function()? extra,
}) {
  final sections = <PageInfoSection>[
    ...?extra?.call(),
    ...PageOperationPolicyContent.of(page, english: _english(context)),
  ];
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    sheetAnimationStyle: AppMotion.sheetStyle(context),
    builder: (context) => ConstrainedBox(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .8),
      child: PageInformationSheet(sections: sections),
    ),
  );
}

/// PageInformationSheet — عناوين ونقاط قابلة للتمرير.
class PageInformationSheet extends StatelessWidget {
  const PageInformationSheet({super.key, required this.sections});

  final List<PageInfoSection> sections;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final accent = AppAccentColor.of(context);
    final english = _english(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpace.lg, 0, AppSpace.sm, 0),
          child: Row(
            children: [
              Icon(Icons.info_outline_rounded,
                  size: AppSizes.iconLg, color: accent.accentForegroundColor),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    english ? 'About this page' : 'معلومات الصفحة',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              IconButton(
                tooltip: english ? 'Close' : 'إغلاق',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.lg, AppSpace.xs, AppSpace.lg, AppSpace.xxl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, section) in sections.indexed) ...[
                  if (index > 0) const SizedBox(height: AppSpace.xl),
                  Semantics(
                    header: true,
                    child: Text(
                      section.title,
                      style: TextStyle(
                        fontSize: AppFontSize.title,
                        fontWeight: FontWeight.w800,
                        color: palette.text,
                      ),
                    ),
                  ),
                  for (final item in section.items)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpace.sm),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Icon(Icons.circle,
                                size: 5, color: palette.textMuted),
                          ),
                          const SizedBox(width: AppSpace.sm + 2),
                          Expanded(
                            child: Text(
                              item,
                              style: TextStyle(
                                fontSize: AppFontSize.body,
                                height: 1.55,
                                color: palette.text,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
