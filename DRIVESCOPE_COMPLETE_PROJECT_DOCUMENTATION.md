# DriveScope: التوثيق التقني والوظيفي الكامل

| البند | القيمة |
|---|---|
| التاريخ | 2026-12-16 |
| نسخة الكود | الالتزام `355f251` على الفرع `feature/vehicle-health-platform` |
| إصدار التطبيق | `0.1.0+1` (`pubspec.yaml`) |
| إصدار الفيرموير في المصدر | telelogger `5.3.0` (مثبّت على الجهاز منذ 2026-12-17)، بروتوكول BLE رقم `2` |
| المتطلبات | `COMPLETE_PROJECT_ANALYSIS_AND_DOCUMENTATION.md` |

**كيف تقرأ هذا الملف**

- المصدر هو الكود الفعلي. عبارة «مؤكد بقراءة الكود» تعني أن السلوك مقروء في المصدر، ولا تعني أنه جُرّب على سيارة.
- نتائج ما شُغّل فعلاً (الاختبارات والتحليل والتجارب المعزولة) موجودة في [القسم 23](#s23) وحده. لم يُختبر شيء على جهاز Freematics أو سيارة أو خادم حقيقي.
- الإحالة `path/file.dart:120` تعني السطر 120 عند الالتزام أعلاه. داخل قسم شاشة واحدة، `:120` وحدها تعني سطراً في ملف الشاشة المذكور أول القسم.
- لكل مشكلة رقم ثابت مثل `CORE-1` أو `BE-3`. الجداول الكاملة في [القسم 21](#s21).
- عنوان الخادم لا يُكتب هنا، ويُشار إلى موضعه في الكود فقط. لا توجد في هذا الملف مفاتيح أو كلمات مرور أو أرقام هياكل.

## المحتويات

1. [الملخص التنفيذي](#s1)
2. [نظرة عامة على المشروع](#s2)
3. [المكدس التقني](#s3)
4. [المعمارية البرمجية](#s4)
    <br>البنية المعمارية العامة · إدارة الحالة · تسلسل الإقلاع · AppController: المسؤوليات حسب مجموعات الدوال · تبديل المركبة وعزل البيانات · جرد العمليات غير المتزامنة والخلفية · معالجة الأخطاء · اللغة والاتجاه والمظهر في main.dart · الإعدادات الأصلية للمنصات
5. [هيكل مجلدات المشروع](#s5)
6. [الجرد الكامل للميزات](#s6)
7. [شرح الميزات وسير عملها](#s7)
    <br>مفاهيم مشتركة لخدمات المجال · خط المراقبة الحية · الفحص التلقائي للأعطال · حالة المراقبة المعروضة · جدول قواعد التنبيه الكامل · دورة حياة شذوذ الحساس · الانحراف التدريجي عن خط الأساس · مركز الإشعارات · العمل في الخلفية · رسالة العودة بعد الغياب · الرحلات: التسجيل التلقائي · مسار الرحلة (GNSS) · العداد ومزامنته · مركز الصيانة · خط الأساس الصحي · محرك الصحة والدرجة · تقارير PDF
8. [توثيق الشاشات](#s8)
    <br>قواعد عامة وجدول شاشات التشخيص · خريطة التنقل في التطبيق كاملاً · الهيكل الرئيسي MainShell · الرئيسية HomeScreen · شاشة الأدوات AllToolsScreen · البيانات الحية LiveDataScreen · الأعطال FaultsScreen · تفاصيل العطل FaultDetailsScreen · الفحص الشامل DiagnosticScannerScreen · أنظمة المركبة VehicleSystemsScreen · سجل تشخيص المركبة وتفاصيل الجلسة · إدارة الجهاز DeviceManagementScreen · التنبيهات NotificationsScreen · المراقبة والتنبيهات MonitoringSettingsScreen · نموذج المواصفات والمنتقي والصورة والشعار · العناصر المشتركة في diagnostic_common.dart · قواعد عامة لبقية الشاشات · شاشة سجل الرحلات — TripsScreen · شاشة مسار الرحلة — TripRouteScreen · شاشة مركز الصيانة — MaintenanceCenterScreen · شاشة خط الأساس الصحي — BaselineScreen · شاشة صحة المركبة — HealthScreen · شاشة سجل صحة المركبة (الخادم) — VehicleHealthRecordScreen · شاشة سجل التشخيص المحلي — HistoryScreen · شاشة مركز التقارير — ReportsCenterScreen · شاشة حالة المزامنة — SyncStatusScreen · شاشة الإعدادات — SettingsScreen · المساعد الذكي: الصفحة الرئيسية — VehicleAssistantScreen (بنية الواجهة فقط) · شاشة المحادثة — AssistantConversationScreen (بنية الواجهة فقط) · شاشة التحليل الذكي للجلسات — AiAnalysisScreen (بنية الواجهة فقط) · الحركة والاتجاه والمفاتيح في الشاشات التي لم تُفصَّل أعلاه
9. [سجل مكوّنات الواجهة ونظام التصميم](#s9)
    <br>مكوّنات الرئيسية والتشخيص والمراقبة · المكوّنات المشتركة ومكوّنات بقية الشاشات · نظام التصميم كما هو في الكود · اللغة والاتجاه عبر التطبيق · جرد الأصول — assets/
10. [الخدمات والأصناف والدوال](#s10)
11. [واجهات الخادم](#s11)
    <br>عناوين الخادم في الكود · عملاء الشبكة · جرد نقاط النهاية · الغلاف والترقيم والمهل · أجسام الطلبات والحقول المقروءة · تصنيف الأخطاء · الخدمات الخارجية · كتالوج المركبات · صورة المركبة
12. [الاتصال بالجهاز وبروتوكول OBD](#s12)
    <br>ملفات طبقة الاتصال في التطبيق · طبقات الاتصال وتوزيع المسؤولية · الأذونات والبحث عن الأجهزة · دورة حياة الاتصال · التأطير والوسوم · طابور الأوامر والأولويات والمهل · جدول الأوامر كما يستخدمها التطبيق · أوضاع OBD وخدمات UDS · تصنيف الردود والأخطاء · كشف بروتوكول المركبة وذاكرته · اكتشاف PIDs وكتالوجها · القراءة الحية · الفحص الشامل · نموذج حالات الأعطال · موقع GNSS عبر BLE · حدود الوصول إلى الأنظمة · مفاتيح التخزين الخاصة بالاتصال والتشخيص
13. [تحليل الفيرموير](#s13)
    <br>مصادر الفيرموير واختصارات المسارات · الفصل بين المنفَّذ والمدعوم عتادياً وما يحتاج عملاً · المخطط المعماري للفيرموير · العتاد الذي يقوده الفيرموير · الإقلاع والحلقة الرئيسية والمهام · علامات الحالة · السكون والإيقاظ وأثرهما على BLE · خادم BLE · السياق الآمن وغير الآمن وتأجيل الأوامر · أوامر BLE كاملة · قيود التمرير · محرك كشف البروتوكول · أكواد الأعطال وVIN · GNSS وMEMS · التخزين على SD · رفع القياسات إلى الشبكة والخصوصية · مفاتيح NVS · ملخص المهل · مكتبة FreematicsPlus · الرسومات والمكتبات الأخرى · الملفات في جذر المشروع · مجلدات الفيرموير المساندة · اختبارات المضيف
14. [معمارية الذكاء الاصطناعي](#s14)
    <br>الخلاصة المعمارية · جرد الميزات الذكية · مخطط تكامل الذكاء الاصطناعي · حدود المسؤولية: التطبيق والخادم · Gemini: ما يثبته الكود وما لا يثبته · الـ prompts: الموجود في التطبيق والموجود في الوثائق · تحليل أكواد الأعطال · التحليل متعدد الجلسات · تحليل السجل المحفوظ (RecordAiAnalysisService) · المساعد الذكي للمركبة · درجة الصحة من الخادم · الحدود المقترحة للحساسات · الشاشات والمكوّنات · السلوك عند غياب الخادم
15. [التخزين المحلي ونماذج البيانات](#s15)
    <br>الجرد الكامل للتخزين المحلي · نماذج البيانات والعلاقات · مخاطر فقدان البيانات
16. [مزامنة البيانات](#s16)
    <br>صندوق الإرسال المؤجل · تدفق المزامنة · منع التكرار · الصندوق المؤجل والعمل دون اتصال
17. [مسارات عمل النظام والمخططات](#s17)
18. [حالة تنفيذ الميزات](#s18)
19. [تقييم الأمان والخصوصية](#s19)
20. [تقييم جودة الكود](#s20)
21. [المشاكل المكتشفة والقيود التقنية](#s21)
22. [التوصيات والميزات المستقبلية](#s22)
23. [نتائج الاختبار والتحقق](#s23)
24. [تقييم الجاهزية للإنتاج](#s24)
25. [الخلاصة](#s25)
- [ملحق أ: الوثائق مقابل الكود](#sa)
- [ملحق ب: أسئلة لم تُحسم](#sb)

<a id="s1"></a>

## 1. الملخص التنفيذي

DriveScope تطبيق Flutter عربي لتشخيص السيارات ومراقبتها عبر جهاز **Freematics ONE+ Model B** والبلوتوث (BLE). يقرأ الأعطال والحساسات، ويراقب السيارة تلقائياً، ويسجل الرحلات والعداد والصيانة، ويعرض تحليلات ذكية تأتي من خادم المشروع.

**الحجم:** 153 ملف Dart ونحو 98,900 سطر في `lib/`، و84 ملف اختبار، وفيرموير معدّل من المصدر الأصلي لـ Freematics.

**ما هو قوي**

- تغطية وظيفية واسعة: فحص شامل متعدد وحدات التحكم، وقراءة حية، وكشف بروتوكول، ورحلات، وصيانة، وتقارير PDF عربية، ومساعد ذكي.
- فصل جيد بين منطق المجال والواجهة في معظم الخدمات، واختبارات آلية كثيرة: **1108 اختباراً ناجحاً** للتطبيق و**58** لمنطق الفيرموير.
- حذر في عرض البيانات: القيمة المجهولة تبقى مجهولة، والتقدير يُسمّى تقديراً، والفحص للقراءة فقط.

**ما يجب معالجته أولاً**

| الأولوية | المشكلة | الرقم |
|---|---|---|
| حرجة | تنبيهات البطارية والشحن والوقود وخليط الوقود لا تنطلق مع الفيرموير الحديث. أُثبت ذلك بتجربة معزولة ([القسم 23](#s23)) | `CORE-1` |
| حرجة | السحب للتحديث في الرئيسية يبدأ بحث بلوتوث حتى والجهاز متصل، فتصبح الحالة «غير متصل» وتتوقف القراءة | `UIA-1` |
| ~~حرجة~~ | أُغلق البحث عن سيارات الآخرين: الخادم يطلب حساباً لكل طلب منذ 2026-12-17. عزل حسابين حقيقيين لم يُجرَّب بعد | `BE-1` |
| حرجة | بلوتوث الجهاز بلا اقتران أو تشفير: أي هاتف قريب يقرأ رقم الهيكل والموقع ويرسل أمر مسح الأكواد | `FW-1` |
| عالية | الفيرموير يرفع رقم الهيكل والموقع والقراءات إلى خادم المصنّع بلا تشفير متى توفرت شبكة | `FW-20` |
| عالية | أمر مسح الأكواد يرد `OK` قبل التنفيذ، والتطبيق يعلن النجاح | `FW-3`، `OBD-11` |

**الحكم على الجاهزية:** مناسب للتطوير والتجربة المحدودة، و**غير جاهز للنشر العام** قبل معالجة البنود أعلاه والتحقق على سيارات حقيقية. التفصيل في [القسم 24](#s24).

<a id="s2"></a>

## 2. نظرة عامة على المشروع

### الغرض والمستخدم

يستهدف التطبيق مالك السيارة الناطق بالعربية: يصل الجهاز بمنفذ OBD-II، ويعرف حالة سيارته وأعطالها ومواعيد صيانتها دون خبرة تقنية. وتوجد شاشات أعمق (الرد الخام، وMode 06، وسجل كشف البروتوكول، والمنفذ اليدوي) لمن لديه خبرة.

### الأجزاء الأربعة للنظام

| الجزء | الموقع | الدور |
|---|---|---|
| تطبيق الهاتف | `lib/` | الواجهة والمنطق والتخزين المحلي |
| فيرموير الجهاز | `Freematics-master/firmware_v5/telelogger/` | الاتصال بالسيارة، وكشف البروتوكول، وخادم BLE |
| المعالج المساعد في الجهاز | مغلق المصدر | ناقل السيارة وبروتوكولاته (CAN وK-Line) |
| خادم المشروع | خارج هذا المستودع | المركبات، وتحليل الأكواد، والمزامنة، والمساعد الذكي |

### المنصات

| المنصة | الوضع |
|---|---|
| Android | المنصة الأساسية. `minSdk 24` و`targetSdk 36` من إعدادات Flutter 3.44.8. تعمل المراقبة في الخلفية بخدمة أمامية |
| iOS | يُبنى ويعمل في المحاكي. لا مراقبة في الخلفية. هدف النشر في المشروع 13.0 بينما يرفض Xcode المثبّت أقل من 15.0، و`flutter run` يتوقف لأن المشروع ما زال يستخدم CocoaPods وهو غير مثبّت |
| macOS وWindows وLinux وweb | مجلدات القوالب موجودة. لم يُعثر على ما يدل على دعم فعلي أو اختبار، وBLE والأذونات مكتوبة لـ Android وiOS |

### مسار البيانات باختصار

```mermaid
flowchart LR
  Car["وحدات السيارة ECU"] --> Cop["المعالج المساعد OBD"]
  Cop --> ESP["ESP32: فيرموير telelogger"]
  GNSS["وحدة GNSS"] --> ESP
  ESP -->|"BLE: ABF0 / FFE1 / FFE2"| App["تطبيق DriveScope"]
  App --> Local[("تخزين الهاتف")]
  App -->|"HTTPS"| Server["خادم المشروع"]
  Server --> AI["نموذج لغوي على الخادم"]
  ESP -.->|"UDP إن توفرت شبكة (FW-20)"| Hub["خادم مصنّع الجهاز"]
  App -.->|"صور وشعارات وخرائط وفك VIN"| Third["خدمات عامة خارجية"]
```

<a id="s3"></a>

## 3. المكدس التقني

### اللغات والأطر

| المجال | التقنية | الإصدار |
|---|---|---|
| التطبيق | Flutter / Dart | Flutter 3.44.8، Dart 3.12.2 (المثبّتان وقت التحليل). قيد المشروع: Dart `>=3.3.0 <4.0.0` |
| الفيرموير | C++ / Arduino على ESP32 عبر PlatformIO | `platform = espressif32` دون تثبيت الإصدار (`FW-19`) |
| اختبارات الفيرموير | C++17 على الحاسوب | `firmware_tests/run_tests.sh` |
| إنتاج الفيديو | Node.js وDart | `video_production/`، خارج التطبيق |

### الاعتماديات المباشرة

| الحزمة | المثبّت | الاستخدام | ملاحظة |
|---|---|---|---|
| `flutter_blue_plus` | 2.3.12 | رابط BLE | مستخدمة بترخيص `License.nonprofit`؛ الاستخدام التجاري يحتاج ترخيصاً (`OBD-22`). أحدث إصدار 2.3.17 |
| `flutter_secure_storage` | 11.2.0 | جلسة الدخول في Keychain أو Keystore | منذ 2026-12-17 |
| `shared_preferences` | 2.5.3 | كل التخزين المحلي تقريباً | غير مناسب لأحجام البيانات الحالية (`DATA-6`) |
| `http` | 1.6.0 | كل طلبات الشبكة | — |
| `intl` | 0.20.2 | التواريخ والأرقام | — |
| `permission_handler` | 12.0.3 | أذونات البلوتوث | الإصدار 13 متاح |
| `pdf`، `printing` | `^3.13.1`، `^5.15.1` | تقارير PDF ومعاينتها | تشكيل العربية يدوي في `arabic_shaper.dart` |
| `flutter_local_notifications` | 23.0.4 | إشعارات النظام | — |
| `flutter_foreground_task` | 11.0.0 | الخدمة الأمامية على Android | — |
| `image_picker`، `image`، `path_provider`، `crypto` | `^1.2.4`، `^4.13.1`، `^2.1.6`، `^3.0.8` | صور المركبات والملفات | — |
| `webview_flutter` | 4.14.1 | محرّك المرآب الافتراضي (صفحة مضمّنة بلا شبكة) | أُضيفت في 2026-12-16 |
| `cupertino_icons` | 1.0.8 | أيقونات | — |

أدوات التطوير: `flutter_test`، `flutter_lints 6.0.0`، `fake_async`. لا توجد حزمة لإدارة الحالة أو التوجيه أو حقن الاعتماديات أو قاعدة بيانات.

### أوامر العمل

| الغرض | الأمر |
|---|---|
| التشغيل | `flutter run` |
| تغيير عنوان الخادم | `--dart-define=HEALTH_API_BASE_URL=...` (يشمل العملاء الأربعة منذ 2026-12-17) |
| جعل تسجيل الدخول اختيارياً | `--dart-define=AUTH_REQUIRED=false` (الافتراضي إلزامي منذ 2026-12-17) |
| تغيير مصدر الخريطة أو إيقافه | `--dart-define=MAP_TILE_URL=...` و`MAP_USER_AGENT=...` |
| التحليل والاختبار | `flutter analyze lib test` ثم `flutter test -j 2` |
| اختبارات الفيرموير | `sh firmware_tests/run_tests.sh` |
| توليد كتالوج المركبات | `tool/vehicle_catalog/build_catalog.dart` |

لا توجد ملفات CI في المستودع.

<a id="s4"></a>

## 4. المعمارية البرمجية

### البنية المعمارية العامة

النمط الفعلي هو **متحكم مركزي واحد** (`AppController`) يملك الخدمات ويعرض الحالة، وفوقه `InheritedNotifier`. لا توجد حزمة لإدارة الحالة (لا Provider ولا Bloc ولا Riverpod) ولا حاوية حقن اعتماديات؛ الحقن يتم عبر معاملات اختيارية في مُنشئ `AppController` (`lib/controllers/app_controller.dart:90-126`) ويُستخدم في الاختبارات.

| الطبقة | المكوّنات | الملفات |
|---|---|---|
| العرض | `MainShell` والشاشات، تقرأ الحالة بـ `AppScope.of(context)` أو `context.controller` | `lib/screens/`، `lib/widgets/` |
| التوصيل بالشجرة | `AppScope extends InheritedNotifier<AppController>` | `lib/controllers/app_scope.dart:7` |
| التنسيق والحالة | `AppController` وجزؤه الخاص بالمراقبة (`part`) وامتداد المساعد | `lib/controllers/app_controller.dart` (5823 سطراً)، `app_controller_monitoring.dart` (1049)، `app_controller_assistant.dart` (438) |
| منطق المجال | `VehicleMonitor`، `LiveAlertEvaluator`، `LocalAlertRules`، `SensorAnomalyTracker`، `NotificationCenter`، `AlertDispatcher`، ومتحكمات الصيانة والرحلات وخط الأساس والعداد | `lib/services/` |
| الوصول للجهاز | `BleObdService` و`DiagnosticScanService` | `lib/ble_obd_service.dart`، `lib/services/diagnostic_scan_service.dart` |
| التخزين والخادم | المستودعات، `PendingSubmissionQueue`، `HealthBackendApi` | `lib/data/`، `lib/services/health_backend_api.dart` |

```mermaid
flowchart TB
  subgraph UI["واجهة Flutter"]
    Main["main.dart: ObdScannerApp / AppPolicies"]
    Boot["_BootShell: لافتات وتنبيهات"]
    Shell["MainShell: خمسة تبويبات في IndexedStack"]
  end
  Scope["AppScope (InheritedNotifier)"]
  subgraph Core["AppController (ChangeNotifier)"]
    Ctl["الحالة والتنسيق"]
    Mon["AppControllerMonitoring (part)"]
    Asst["AppControllerAssistant (extension)"]
  end
  subgraph Services["خدمات المجال"]
    VM["VehicleMonitor"]
    Rules["LiveAlertEvaluator / LocalAlertRules"]
    Track["SensorAnomalyTracker"]
    NC["NotificationCenter"]
    AD["AlertDispatcher"]
    Trip["TripLogController / TripRouteTrackingService"]
    Maint["MaintenanceCenterController / OdometerSynchronizationService"]
    Base["BaselineController"]
  end
  BLE["BleObdService: طابور أوامر بأولويات"]
  Scan["DiagnosticScanService"]
  Store[("SharedPreferences وملفات التطبيق")]
  Outbox["PendingSubmissionQueue"]
  API["HealthBackendApi"]
  OS["إشعارات النظام والخدمة الأمامية"]
  Main --> Scope --> Ctl
  Boot --> Ctl
  Shell --> Scope
  Ctl --- Mon
  Ctl --- Asst
  Mon --> VM
  Ctl --> Rules --> Track
  Track --> NC --> AD --> OS
  Ctl --> Trip
  Ctl --> Maint
  Ctl --> Base
  Ctl --> Scan --> BLE
  Ctl --> Store
  Ctl --> Outbox --> API
```

### إدارة الحالة

1. `main()` ينشئ نسخة واحدة من `AppController` ويضعها في `AppScope` فوق `ObdScannerApp` (`lib/main.dart:23-30`).
2. كل ويدجت يستدعي `AppScope.of(context)` يصبح تابعاً للمتحكم، ويُعاد بناؤه عند **أي** `notifyListeners()`. لا توجد تبعية جزئية (لا `InheritedModel` ولا `select`).
3. الخدمات الفرعية هي نفسها `ChangeNotifier`: ‏`NotificationCenter`، ‏`MonitoringSettings`، ‏`VehicleMonitor`، ‏`SensorAnomalyTracker`، ‏`BaselineController`، ‏`TripLogController`، ‏`TripRouteTrackingService`، ‏`MaintenanceCenterController`، ‏`OdometerSynchronizationService`، ‏`UserLastActiveTracker`، ‏`VehicleAssistantController`، ‏`PendingSubmissionQueue`، ‏`VehicleImageRepository`، ‏`VehicleSpecStore`، ‏`StreetTileService`، ‏`VehicleCatalog`. بعضها يُستمع إليه مباشرة في الشاشة، وثلاثة منها (`maintenanceCenter`، `monitoringSettings`، `monitor`) يعيد المتحكم بث تغيّرها.
4. `AppController.notifyListeners` معاد تعريفه ليصمت بعد `dispose` (`app_controller.dart:991-994`)، لأن مهام كثيرة غير منتظَرة قد تنتهي بعد الإغلاق.
5. التجميع الوحيد لتقليل الإشعارات: رسائل سجل BLE تُجمع في إشعار واحد كل 300 مللي ثانية (`:968`)، و`_onMonitorChanged` يقارن توقيعاً قبل الإشعار (`app_controller_monitoring.dart:497-506`).

#### علاقات الخدمات

```mermaid
flowchart LR
  AC["AppController"]
  Port["_ControllerMonitorPort"]
  VM["VehicleMonitor"]
  MS["MonitoringSettings"]
  Ev["LiveAlertEvaluator"]
  SAT["SensorAnomalyTracker"]
  NC["NotificationCenter"]
  AD["AlertDispatcher"]
  SN["LocalSystemNotifier"]
  BH["ForegroundServiceMonitorHost"]
  BC["BaselineController"]
  TL["TripLogController"]
  OB["PendingSubmissionQueue"]
  VM -->|"readDtcs / sampleSensors / onDtcChange"| Port --> AC
  MS -->|"التفضيلات ولقطات الأعطال"| VM
  MS -->|"thresholdsFor"| Ev
  BC -->|"preliminary"| Ev
  AC -->|"LiveSample"| TL
  AC -->|"LiveSample"| BC
  AC -->|"LiveSample"| Ev -->|"LiveAlertEvaluation"| SAT
  SAT -->|"المرشحون مع معرّف الحلقة"| NC
  SAT -->|"onSync"| OB
  NC -->|"posted / changed"| AD --> SN
  NC -->|"posted / changed"| OB
  AD -->|"onInAppAlert"| AC
  AC --> BH
```

### تسلسل الإقلاع

| # | الخطوة | الموقع |
|---|---|---|
| 1 | `WidgetsFlutterBinding.ensureInitialized()` ثم `initializeDateFormatting('ar')` | `lib/main.dart:21-22` |
| 2 | إنشاء `AppController` ثم **انتظار** `loadPreferences()`: المظهر، وتقليل الحركة، والاهتزاز، واختيار الماركة والموديل والسنة | `main.dart:23-24`، `app_controller.dart:626-665` |
| 3 | بلا انتظار: `loadHistory()` و`loadHealthData()` و`VehicleCatalog.shared.load()` | `main.dart:25-29` |
| 4 | `runApp(AppScope(...))` وعرض `SplashScreen` لمدة 1500 مللي ثانية ثابتة | `main.dart:30, 46` |
| 5 | `_BootShell`: بعد أول إطار يُستدعى `startServices()`، ثم يُسجَّل `AppLifecycleListener`، ثم `userActivity.onForeground()`، ثم الاشتراك في `inAppAlerts` و`notificationOpenRequests` و`notificationCenter` | `main.dart:110-132` |
| 6 | `startServices()` (مرة واحدة بفضل `_started`): اشتراكات BLE (`scanResults`، `status`، `infoChanges`)، مستمع الصيانة، `odometerSync.start()`، تحميل مسارات الرحلات والخرائط والإشعارات | `app_controller.dart:904-949` |
| 7 | `_startMonitoringServices()`: مستمعو التفضيلات والمراقب ومركز الإشعارات، `alertDispatcher.start()`، تحميل التفضيلات ثم `_refreshMonitoring()`، تهيئة إشعارات النظام واستهلاك النقرة التي فتحت التطبيق | `app_controller_monitoring.dart:367-383` |
| 8 | تحميل صندوق الإرسال ثم أول مزامنة، ومؤقت كل 5 دقائق | `app_controller.dart:951-953` |
| 9 | `_loadLiveFavorites()` و`_restoreLastVehicle()` (ثم `_vehicleRestoreDone = true`)، والاشتراك في `debugLogs` | `:954-972` |
| 10 | طلب أذونات البلوتوث ثم `_autoReconnect()` إلى آخر جهاز | `:974, 3724-3733` |

نتيجتان عمليتان. الأولى: لا تبدأ أي خدمة قبل انتهاء شاشة البداية. والثانية: `loadHealthData()` يعمل قبل استعادة المركبة المسجّلة، فيبدأ بهوية مؤقتة (`profile:...`) تُرحَّل لاحقاً إلى `vehicle:<id>`.

#### ترتيب التنظيف `dispose()`

`app_controller.dart:997-1028`: رفع `_disposed`، ثم إلغاء اشتراكات BLE والمؤقتات (`_debugNotifyTimer`، `_outboxTimer`، `_maintenancePlanDebounce`)، ثم `_disposeMonitoringServices()` (إزالة المستمعين والاشتراكات، و`alertDispatcher`، و`monitor`، وإيقاف الخدمة الأمامية، و`systemNotifier`، و`vehicleImages`، و`anomalyTracker`، و`monitoringSettings`، وإغلاق قناتي البث)، ثم `outbox` و`assistant` و`healthBackend`، ثم خدمات العداد والنشاط وخط الأساس والصيانة والرحلات والمسارات والخرائط، ثم `notificationCenter`، ثم `bleService` والمستودعات.

لا يستدعي أي ويدجت `AppController.dispose()` في التطبيق الفعلي؛ النسخة تعيش عمر العملية، وهذا المسار تستخدمه الاختبارات. لذلك لا يجوز الاعتماد عليه لحفظ بيانات عند الإغلاق.

### `AppController`: المسؤوليات حسب مجموعات الدوال

الأسطر من `lib/controllers/app_controller.dart` ما لم يُذكر غير ذلك.

| المجموعة | الأسطر | أهم الدوال |
|---|---|---|
| المُنشئ وملكية الخدمات | 89-316 | إنشاء كسول (`late final`) لـ `scanService`، `monitor`، `alertDispatcher`، `tripLog`، `tripRoutes`، `odometerSync`، `assistant` وغيرها |
| المظهر والحركة والاهتزاز | 318-356، 667-685 | `setThemeMode`، `setReduceMotion`، `setHapticsEnabled`، `vehicleInMotion` |
| اختيار الماركة والموديل والسنة | 358-431 | `setVehicle`، `clearVehicle`، `_persistVehicle` |
| تسجيل المركبة واختيارها ومواصفاتها | 433-624 | `selectVehicle`، `saveVehicleDetails`، `updateVehicleSpecs`، `_sendVehicleSpecs` |
| حالة الاتصال وحراس التشخيص | 687-741، 2063-2092 | `canDiagnose`، `vinMismatch`، `_guardDiagnostics`، `diagnoseBlockReason` |
| سجل الفحوص العام | 845-893 | `loadHistory`، `clearHistory`، `_saveRecord` (آخر 100 سجل) |
| الإقلاع والتنظيف | 895-1028 | `startServices`، `dispose` |
| البحث والاتصال والفصل | 1030-1090، 3724-3748 | `scan`، `connect`، `disconnect`، `reconnectLastDevice` |
| تنفيذ الأوامر والقراءات المفردة | 1092-1358، 3318-3366 | `executeCommand`، `readPid`، `readBattery`، `_quickVehicleRead`، `readVin`، `readVinForRegistration`، `readOdometerFromVehicle`، `sendManualCommand` |
| قراءة الأعطال ومسحها وإطار التجميد | 1360-1630، 4005-4079 | `readDtc`، `_readDtcV2`، `readDtcFreezeFrame`، `clearFaultCodes`، `_refreshMilStatus` |
| تقارير PDF | 1632-1861، 4422-4641 | `buildReportData`، `generateReportPdf`، `generateSectionReport`، `maintenanceReportSections`، `baselineReportSections`، `prePostRepairSections` |
| تحليل الأعطال | 1863-2061، 2094-2132 | `analyzeDtcCodes`، `buildDtcAnalysisContext`، `_runDtcAnalysis`، `_attachAnalysisToLatestDtcScan` |
| سجل الصحة والهوية | 2134-2727 | `saveLatestHealthScanToServer`، `_syncHealthIdentity`، `loadHealthData`، `_persistDtcScan`، `runHealthScan` |
| الفحص الأول عند الاتصال | 2729-3068 | `_maybeRunFirstConnectionScan`، `_performFirstConnectionScan` |
| مخزن قراءات الحساسات | 3070-3130 | `_queueHealthReading`، `flushHealthReadings` |
| سجل الصيانة والتحقق من الإصلاح | 3132-3316 | `addMaintenanceRecord`، `verifyMaintenanceRecord`، `deleteHealthRecord` |
| البيانات الحية | 3368-3479، 5318-5687 | `toggleLive`، `_stopLive`، `_liveTick`، `_readLiveValuesV2`، `_readLiveValuesLegacy`، `_ingestLiveValues`، `_onLiveSample` |
| الفيرموير وكشف البروتوكول | 3481-3716 | `refreshDeviceStatus`، `connectionPhase`، `retryVehicleConnection`، `selectVehicleProtocol`، `_syncVehicleProtocol` |
| تغيّر معلومات الجهاز | 3750-3781 | `_onDeviceInfoChanged` |
| المركبة النشطة واستعادتها | 3783-3920 | `_onActiveVehicleChanged`، `_restoreLastVehicle`، `_autoAssociateVehicle` |
| الفحص الشامل | 3922-4270 | `runComprehensiveScan`، `cancelComprehensiveScan`، `updateSessionNotes` |
| تنبيهات الأعطال | 4272-4324 | `_postDtcScanAlerts`، `_postCriticalFaultAlerts` |
| الصيانة والرحلات وخط الأساس | 4326-4420 | `_onMaintenanceChanged`، `_onTripCompleted`، `_onTripDeletedByUser`، `_createBaselineController` |
| صندوق الإرسال ومزامنة العداد | 4643-4945 | `_enqueueSubmission`، `_pullRemoteOdometer`، `_fetchTripChanges`، `syncPendingSubmissions`، `_sendPending` |
| تنبيهات الخادم ودرجة الصحة | 4947-5052 | `refreshBackendNotifications`، `refreshRemoteHealthScore`، `evaluateRemoteHealthScore` |
| التحليل متعدد الجلسات | 5054-5316 | `submitMultiSessionAnalysis`، `resumeMultiAnalysis` (مهلة متابعة 3 دقائق بتأخير 3 ثم حتى 20 ثانية) |
| تسجيل البيانات الحية | 5689-5818 | `startLiveRecording`، `stopLiveRecording` (7200 عينة كحد أقصى في الذاكرة، نحو 600 عينة بعد التخفيض، وآخر 20 تسجيلاً) |
| المراقبة (ملف `part`) | `app_controller_monitoring.dart` كاملاً | `monitoringStatus`، `onAppLifecycleChanged`، `_syncLiveCollection`، `_maybeCheckBaselineDrift`، `_monitorReadDtcs`، `_onMonitorDtcChange`، `_syncBackground` |
| سياق المساعد | `app_controller_assistant.dart` كاملاً | قراءة فقط: يبني مرفقات المساعد من حالة المركبة النشطة (`assistantOverview`، `assistantLiveSnapshot`، `assistant*Attachments`) ولا يرسل أوامر للجهاز |

#### حقول الحالة التي يجب معرفتها قبل التعديل

| الحقل | المعنى | ملاحظة |
|---|---|---|
| `_status` | حالة BLE كما تبثها الخدمة | `connected` لا يعني أن ECU ترد |
| `_vehicleDetails` | المركبة المسجّلة النشطة | مفتاحها `vehicle:<id>` عبر `_activeVehicleKey` |
| `_healthVehicleId` | هوية سجل الصحة | قد تكون `adapter:` أو `profile:` أو `vin:` أو `vehicle:`؛ لا تنخفض رتبتها (`:2370`) |
| `_vin` | آخر VIN قُرئ من الجهاز | يحكم `vinMismatch`، ولا يُمسح إلا في `disconnect()` (`:1065`) |
| `_busy`، `_comprehensiveScanning`، `_healthScanning`، `_detectionActionBusy` | عمليات حصرية | تؤجّل المراقبة؛ وهي أعلام منطقية لا عدّادات |
| `_liveEnabled`، `_liveFetching`، `_liveTickCount` | الجمع الحي | `_liveEnabled` يتبع شروط المراقبة لا الشاشة |
| `_appInBackground`، `_userRequestedDisconnect` | دورة الحياة والفصل المقصود | تؤثران في الخدمة الأمامية وفي تنبيه الانقطاع |
| `_dtcAnalysisSeq`، `_dtcAnalysisJobSignature` | ترتيب طلبات التحليل ومنع تكرارها | نتيجة أقدم لا تستبدل الأحدث |

مفاتيح `SharedPreferences` التي يكتبها المتحكم مباشرة: `app_theme_mode_v1`، `ui_reduce_motion_v1`، `ui_haptics_v1`، `vehicle_make_v1`، `vehicle_model_v1`، `vehicle_year_v1`، `selected_vehicle_v1`، `device_vehicle_map_v1`، `vehicle_protocol_map_v1`، `live_favorites_v1`، وبادئات لكل مركبة: `vehicle_health_first_scan_v1.`، `multi_analysis_v1.`، `live_recordings_v1.`. وسجل الفحوص العام في `inspection_history_v1` (`lib/history_repository.dart:7`).

#### النماذج العامة في `lib/models.dart`

- `PidReading`: نتيجة PID مفكوكة. `displayValue` يعرض `detail` إن وُجد، وإلا القيمة مع الوحدة.
- `InspectionRecord`: سجل أمر أو فحص (عنوان، نتيجة، نجاح، رد خام). **لا يحمل معرّف مركبة.**
- `VehicleDetailsRecord`: المركبة المسجّلة (الاسم، VIN، `vinSource` بقيمة `device` أو `manual` أو `search`، والمواصفات).
- `HistoryRepository`: حفظ متسلسل بطابور `_saveQueue` لمنع تسابق القراءة والكتابة، وبحد 100 سجل. `load()` يعيد قائمة فارغة عند JSON تالف بلا نسخة احتياطية، بخلاف `NotificationCenter` و`MonitoringSettings`.

### تبديل المركبة وعزل البيانات

ما الذي يشغّله: `selectVehicle` من شاشة الرئيسية، أو `saveVehicleDetails` بعد التسجيل، أو استعادة آخر مركبة، أو ربط الجهاز بمركبة عند الاتصال.

1. `_stopLive()`: تصفير القيم المعروضة، وإنهاء التسجيل، وتفريغ خط الأساس والقراءات المعلّقة.
2. `_switchRegisteredHealthIdentity`: إن كانت الهوية السابقة `vehicle:` تُبدَّل فوراً وتُفرَّغ قوائم الصحة في الذاكرة.
3. تصفير الأكواد وإطار التجميد ونتيجة الفحص والتحليل.
4. `_onActiveVehicleChanged()` (`:3790-3834`): تصفير مقيّم التنبيهات والقيم الحية، وتحميل الصيانة والرحلات وخط الأساس والتسجيلات والتحليلات، وسحب العداد من الخادم، وتحديث تنبيهات الخادم ودرجة الصحة، وحفظ الاختيار، وربط الجهاز بالمركبة.
5. `_onMonitoredVehicleChanged`: تحميل سجل الشذوذ، والحدود، والصورة، ثم `_refreshMonitoring()`.
6. `_syncHealthIdentity` ثم `loadHealthData`.

آليات العزل الموجودة: كل عملية طويلة تلتقط معرّف المركبة قبل البدء وتقارنه بعد الانتظار، والمخازن مفصولة بمفتاح `vehicle:<id>`، ونتيجة الفحص التلقائي تُهمل إن تغيّرت المركبة أثناء القراءة (`vehicle_monitor.dart:247, 261`).

| البيانات | معزولة لكل مركبة؟ | الدليل |
|---|---|---|
| سجل الصحة والأعطال والصيانة والرحلات والتسجيلات والتحليلات واللقطات والشذوذ والحدود | نعم | مفاتيح بلاحقة `vehicle:<id>` |
| الإشعارات | نعم، بحقل `vehicleId` | تنبيهات مستوى الجهاز (`vehicleId = null`) تظهر لكل المركبات |
| `inspection_history_v1` (سجل الفحوص العام) و`lastDtcScanTime` | **لا** | لا معرّف مركبة في `InspectionRecord` |
| `_lastMilStatus` و`_liveStft` و`_liveLtft` و`_readings` و`_lastNotificationSync` | **لا تُصفَّر عند التبديل** | انظر المشكلتين CORE-5 وCORE-9 |

الترحيل: عند الانتقال من هوية أدنى (`adapter:` أو `profile:` أو `vin:`) إلى `vehicle:` يُنقل السجل كله إلى المركبة الجديدة (`:2457-2465`) دون التحقق من أن السجل القديم يخصها.

### جرد العمليات غير المتزامنة والخلفية

| العملية | المالك | الفاصل | نقطة الإلغاء |
|---|---|---|---|
| فحص الأعطال التلقائي `_dtcTimer` | `VehicleMonitor` | 60 ث من بداية إلى بداية؛ أول فحص بعد 15 ث؛ إعادة بعد 5 ث عند الانشغال | `_stop()` عند فقد الشروط، و`dispose` |
| دورة الحساسات `_sensorTimer` | `VehicleMonitor` | متكيّف، انظر الجدول التالي؛ 5 ث عند الانشغال | كالسابق |
| مزامنة صندوق الإرسال `_outboxTimer` | `AppController:952` | 5 دقائق، إضافة إلى كل إدراج وعودة التطبيق للواجهة | `dispose` فقط |
| تأجيل إرسال خطة الصيانة | `AppController:4334` | مرة بعد 5 ث من آخر تغيّر | يعاد ضبطه، و`dispose` |
| تأجيل مزامنة تفضيلات التنبيه | `app_controller_monitoring.dart:782` | مرة بعد 3 ث | يعاد ضبطه، و`dispose` |
| مهلة الخدمة الأمامية بعد الانقطاع | `app_controller_monitoring.dart:1003` | مرة بعد 10 دقائق | عودة الاتصال، و`dispose` |
| تجميع إشعارات سجل BLE | `AppController:968` | 300 مللي ثانية | `dispose` |
| تذكير التنبيهات `_reminderTimer` | `AlertDispatcher:132` | فحص كل دقيقة؛ التذكير نفسه كل 10 دقائق افتراضياً وبحد 3 مرات | يتوقف حين لا يوجد ما يُذكَّر به |
| استطلاع `STAT?` | `BleObdService:1144` | 20 ث (فيرموير v2) وعند فراغ الطابور | `_teardownLink` |
| استطلاع كشف البروتوكول | `BleObdService:1128` | 2 ث أثناء العرض أو الكشف | انتهاء المراقبين |
| إعادة الاتصال | `BleObdService:1240` | 2، 4، 8، 15، 30، 30، 60، 60 ث، ثم كل 60 ث بلا حد | فصل المستخدم أو نجاح الاتصال |
| فحص انحراف خط الأساس | `_maybeCheckBaselineDrift` | كل 5 دقائق من الجمع، بلا مؤقت | يتوقف مع الجمع |
| حفظ قراءات الصحة | `_queueHealthReading` | 16 قراءة أو 60 ث، بلا مؤقت | يُفرَّغ عند `_stopLive` و`disconnect` |
| سحب العداد والرحلات | `_pullRemoteOdometer` | مرة كل 15 دقيقة لكل مركبة كحد أدنى، عند التبديل أو العودة للواجهة | لا مؤقت |
| متابعة التحليل المتعدد | `submitMultiSessionAnalysis` | 3 إلى 20 ث حتى 3 دقائق | `cancelMultiAnalysisPolling` |
| مهلة صمت الرحلة | `TripDisconnectHandler` | دقيقتان | قراءة جديدة أو إنهاء الرحلة |
| مؤقتات الشاشات | `live_data_screen.dart:107` (1 ث)، `trips_screen.dart:230` (1 ث)، `vehicle_overview_carousel.dart:419` (5 ث)، `history_screen.dart:40` (300 مللي ثانية) | كما هو مذكور | `State.dispose` |

الاشتراكات الدائمة في المتحكم: `scanResults`، `status`، `infoChanges`، `debugLogs`، ثم `notificationCenter.posted` و`notificationCenter.changed` و`systemNotifier.taps`. وفي `_BootShell`: ‏`inAppAlerts` و`notificationOpenRequests`. كلها تُلغى في `dispose` المقابل.

### معالجة الأخطاء

| المستوى | الأسلوب |
|---|---|
| أوامر المستخدم | رسالة عربية في `_error`، ولا تُرمى الاستثناءات إلى الشاشة |
| القراءات المفردة | تصنيف `ObdErrorKind` في `lastVehicleReadError` لتختار الشاشة الرسالة |
| الفحص التلقائي والجمع | صامت: يُسجَّل ويُعاد في الدورة التالية |
| الخادم | `HealthApiException`؛ نقطة نهاية غير منشورة (404/405/501) حالة متوقعة لا خطأ؛ والإرسال يُعاد من الصندوق |
| التخزين | نسخة احتياطية للنص التالف في `NotificationCenter` و`MonitoringSettings` و`PendingSubmissionQueue` |
| المستوى العام | **لا يوجد**: لا `FlutterError.onError` مخصص، ولا `runZonedGuarded`، ولا خدمة تقارير أعطال |

`loadPreferences()` يُنتظر قبل `runApp` بلا `try`؛ فإن رمى `SharedPreferences` استثناءً فلن تظهر أي واجهة.

### اللغة والاتجاه والمظهر في `main.dart`

`locale` ثابتة على `ar` (السطر 64). و`supportedLocales` تضم `en`، وفي الشاشات نصوص إنجليزية جاهزة، لكن لا يوجد إعداد لتغيير اللغة، فلا يصل المستخدم إلى الإنجليزية. ويضاف إلى ذلك أن `Directionality` مثبّت على RTL لكل الشجرة (السطر 79)، فلن تنقلب الواجهة إلى LTR حتى لو تغيّرت اللغة.
- القيم اللاتينية (VIN، الأكواد، السجلات) تُلفّ بـ `TextDirection.ltr` في مواضعها داخل الشاشات.
- المظهر: `themeMode` من المتحكم، والافتراضي `ThemeMode.dark`. يُحفظ `light` أو `dark` أو `system` في `app_theme_mode_v1`.
- الألوان: `AppTheme.light/dark(controller.themeSettings.colors)`، وتُحفظ في `app_theme_colors_v1`. الافتراضي هو ألوان DriveScope الأصلية.
- `AppPolicies` (السطر 337): تقليل الحركة حين يطلبه النظام أو المستخدم أو أثناء حركة المركبة (≥ 5 كم/س)، وتكبير الخط بين 1 و1.6، وعرض أقصى للتطبيق 1100 نقطة.
- مستمع لمس شفاف على كامل الشجرة يسجل نشاط المستخدم (السطر 81).

### الإعدادات الأصلية للمنصات

| البند | القيمة | الموقع |
|---|---|---|
| معرّف Android | `com.example.obd3_scanner` (قيمة القالب) | `android/app/build.gradle.kts:8, 24` |
| `compileSdk` | 37؛ أما `minSdk` و`targetSdk` فمن إعدادات Flutter | `:12, 27-28` |
| توقيع الإصدار | **مفاتيح debug** مع ملاحظة TODO | `:33-38` |
| Java وKotlin وAGP وGradle | 17؛ 2.3.20؛ 9.1.1؛ 9.3.1 | `build.gradle.kts`، `settings.gradle.kts`، `gradle-wrapper.properties` |
| الكود الأصلي | `MainActivity` فارغ يرث `FlutterActivity` | `MainActivity.kt` |
| معرّف iOS | `com.example.obd3Scanner`، الحد الأدنى iOS 13.0 | `ios/Runner.xcodeproj/project.pbxproj` |
| الاستحقاقات | لا يوجد ملف `.entitlements` | `ios/Runner/` |
| كود iOS | `AppDelegate` يضبط مندوب الإشعارات ويسجل الإضافات، و`SceneDelegate` فارغ | `ios/Runner/AppDelegate.swift` |
| إصدار التطبيق | `0.1.0+1`، ومكرر كنص ثابت في `app_controller.dart:3521` | `pubspec.yaml` |

أذونات Android: الإنترنت، و`BLUETOOTH_SCAN` (بعلم `neverForLocation`) و`BLUETOOTH_CONNECT`، وأذونات البلوتوث والموقع الدقيق حتى API 30 فقط، والإشعارات، والاهتزاز، والخدمة الأمامية من نوع `connectedDevice`، وقفل التشغيل. و`RECEIVE_BOOT_COMPLETED` محذوف عمداً. لا إذن موقع على Android 12 فأعلى لأن موقع الرحلة يأتي من جهاز Freematics لا من الهاتف.

أذونات iOS المعلنة: البلوتوث، والكاميرا، ومكتبة الصور. ولم يُعلن إذن موقع.

<a id="s5"></a>

## 5. هيكل مجلدات المشروع

| المسار | المحتوى | ملفات متتبَّعة |
|---|---|---|
| `lib/` | كود التطبيق. التفصيل في [القسم 10](#s10) | 153 |
| `lib/controllers/` | المتحكم المركزي وأجزاؤه | 4 |
| `lib/data/` | المستودعات والتخزين وصندوق الإرسال | 11 |
| `lib/models/` | نماذج البيانات | 23 |
| `lib/services/` | منطق المجال وعملاء الشبكة | 50 |
| `lib/screens/` و`home_widgets/` | الشاشات | 39 |
| `lib/widgets/` و`lib/theme/` | المكوّنات المشتركة ونظام التصميم | 18 |
| `test/` | اختبارات الوحدة والواجهة | 84 |
| `assets/` | الخطوط والأصوات وكتالوج المركبات | 11 |
| `android/`، `ios/` | مشروعا المنصتين | 23، 41 |
| `linux/`، `macos/`، `windows/`، `web/` | قوالب Flutter لمنصات غير مستهدفة | 64 |
| `Freematics-master/` | مصدر Freematics مع تعديلات المشروع | 250 |
| `firmware_release/` | صور الفيرموير الجاهزة 5.1.0 (للرجوع) و5.2.0 و5.2.1 و5.3.0 | 21 |
| `firmware_tests/`، `firmware_patch/` | اختبارات المضيف ورقعة قديمة | 6، 2 |
| `tool/` | أدوات التطوير: معاينة ببيانات وهمية، وبناء الكتالوج | 12 |
| `video_production/` | إنتاج فيديو الشرح، وفيه ملف فيديو بحجم 30 MB داخل git | 60 |
| `design_proposals/`، `docs/`، `platform_snippets/` | مقترحات تصميم ووثائق قديمة | 34، 2، 2 |
| الجذر | نحو 60 وثيقة Markdown، ونسخ قديمة من ملفات الفيرموير (`FreematicsOBD.*`، `ble_spp_server.*`) غير مستخدمة | — |

**قواعد العمل في المشروع** موجودة في `Rules.md`: لا حذف ولا تغيير تصميم دون موافقة المالك، وإعادة استخدام الموجود قبل إنشاء جديد.

<a id="s6"></a>

## 6. الجرد الكامل للميزات

الجدول يشمل الميزات الظاهرة والخفية والخدمات الخلفية. الحالة والملفات والمشاكل لكل ميزة في [القسم 18](#s18).

### الاتصال والجهاز

| الميزة | الاسم التقني | أين تظهر | الشرح |
|---|---|---|---|
| البحث عن الجهاز والاتصال | `BleObdService.scan` / `connect` | إدارة الجهاز، الرئيسية | [12](#s12) |
| إعادة الاتصال التلقائي | `_scheduleReconnect` / `retryReconnectNow` | خفية؛ الشارة «إعادة الاتصال» | [12](#s12) |
| معرفة إصدار الفيرموير وقدراته | `FirmwareInfo` | إدارة الجهاز | [12](#s12) |
| كشف بروتوكول المركبة وأدواته | `VehicleConnectionCard` / `DetectionStatus` | إدارة الجهاز | [12](#s12)، [13](#s13) |
| تذكّر بروتوكول كل مركبة | `vehicle_protocol_map_v1` / `PHINT=` | خفية | [12](#s12) |
| سجل الكشف وتصديره | `fetchDetectionLog` | بطاقة الكشف | [12](#s12) |
| المنفذ اليدوي والسجل التقني | `sendManualCommand` | الإعدادات | [8](#s8) |

### التشخيص

| الميزة | الاسم التقني | أين تظهر | الشرح |
|---|---|---|---|
| قراءة الأعطال السريعة | `FaultsScreen` | الأدوات ← الأعطال | [8](#s8) |
| الأعطال المخزّنة والمعلّقة والدائمة | `DtcState` | الأعطال، الفحص الشامل | [12](#s12) |
| الفحص الشامل | `DiagnosticScanService` | الفحص الشامل | [12](#s12) |
| إطار التجميد | `FreezeFrameRecord` | الأعطال، الفحص الشامل | [12](#s12) |
| نتائج Mode 06 | `MonitorTestResult` | الفحص الشامل | [12](#s12) |
| مسح الأكواد | `clearFaultCodes` | الفحص الشامل | [8](#s8)، [13](#s13) |
| أنظمة المركبة | `VehicleSystemsScreen` | الأدوات | [8](#s8) |
| بطاقة العطل المختصرة والأعطال المترابطة | `DiagnosticFaultCard` / `RelatedFaultsAnalyzer` | الأعطال، الفحص الشامل | [14](#s14) |
| البحث عن كود يدوياً | `FaultDetailsScreen` | الأعطال | [8](#s8) |
| الفحص الأول التلقائي | `_maybeRunFirstConnectionScan` | خفية، مرة لكل مركبة | [4](#s4) |

### البيانات الحية والمراقبة

| الميزة | الاسم التقني | أين تظهر | الشرح |
|---|---|---|---|
| البيانات الحية والمقاييس | `LiveDataScreen` / `LiveGauge` | البيانات الحية | [8](#s8)، [12](#s12) |
| الحساسات المفضلة | `_favoriteLiveKeys` | الرئيسية، البيانات الحية | [8](#s8) |
| تسجيل جلسة حية | `startLiveRecording` | البيانات الحية | [8](#s8) |
| الجمع التلقائي المستمر | `VehicleMonitor.sensorTick` | خفية | [7](#s7) |
| الفحص الدوري للأعطال كل 60 ثانية | `VehicleMonitor.dtcTick` | خفية؛ التنبيهات | [7](#s7) |
| قواعد التنبيه الحي | `LiveAlertEvaluator` | التنبيهات | [7](#s7) |
| شذوذ الحساسات | `SensorAnomalyTracker` | البيانات الحية، التنبيهات | [7](#s7) |
| التغيّر التدريجي عن المرجع | `detectBaselineDrift` | التنبيهات | [7](#s7) |
| حدود قابلة للضبط لكل مركبة | `MonitoringSettings` | إعدادات المراقبة | [7](#s7)، [8](#s8) |
| العمل في الخلفية (Android) | `ForegroundServiceMonitorHost` | إشعار دائم | [7](#s7) |

### التنبيهات

| الميزة | الاسم التقني | أين تظهر | الشرح |
|---|---|---|---|
| مركز الإشعارات | `NotificationCenter` | التنبيهات | [7](#s7) |
| إشعارات النظام والأصوات والاهتزاز | `LocalSystemNotifier` | نظام الهاتف | [7](#s7) |
| اللافتة الحرجة والتذكير | `AlertDispatcher` / `_BootShell` | أعلى التطبيق | [7](#s7) |
| رسالة العودة بعد الغياب | `SmartWelcomeBackCard` | الرئيسية | [7](#s7) |

### المركبات

| الميزة | الاسم التقني | أين تظهر | الشرح |
|---|---|---|---|
| تسجيل المركبة والبحث عنها | `HttpVehicleManagementApi` | الرئيسية | [8](#s8)، [11](#s11) |
| ربط الجهاز بمركبته تلقائياً | `_autoAssociateVehicle` / `device_vehicle_map_v1` | خفية | [4](#s4) |
| كتالوج المركبات دون إنترنت | `VehicleCatalog` | المنتقي | [11](#s11) |
| قراءة VIN وفكه | `VinDecoder` | نموذج الإضافة | [11](#s11) |
| مواصفات المركبة | `VehicleSpecForm` | الرئيسية | [8](#s8) |
| صورة المركبة وشعار الشركة | `VehicleImageRepository` / `VehicleLogoService` | بطاقة المركبة | [11](#s11) |

### الصحة والصيانة

| الميزة | الاسم التقني | أين تظهر | الشرح |
|---|---|---|---|
| درجة الصحة المحلية والملاحظات | `HealthAnalysisEngine` | الصحة | [7](#s7) |
| درجة الصحة من الخادم | `RemoteHealthScoreCard` | الصحة | [14](#s14) |
| خط الأساس الصحي | `BaselineController` | خط الأساس | [7](#s7) |
| سجل أكواد عبر الزمن | `DtcRecord` | الصحة | [7](#s7)، [15](#s15) |
| مركز الصيانة والصيانة الدورية | `MaintenanceCenterController` | مركز الصيانة | [7](#s7) |
| سجل الصيانة | `MaintenanceRecord` | الصحة، مركز الصيانة | [7](#s7) |
| سجل التشخيص المحلي | `HistoryScreen` | السجل | [8](#s8) |
| سجل الجلسات والصحة من الخادم | `VehicleDiagnosticHistoryScreen` / `VehicleHealthRecordScreen` | بطاقة المركبة، الصحة | [8](#s8)، [11](#s11) |

### الرحلات والعداد

| الميزة | الاسم التقني | أين تظهر | الشرح |
|---|---|---|---|
| تسجيل الرحلات التلقائي | `TripLogController` / `TripRecorder` | الرحلات | [7](#s7) |
| استعادة رحلة مقطوعة | `_recoverInterrupted` | خفية | [7](#s7) |
| مسار الرحلة ورسمه | `TripRouteTrackingService` / `TripRouteScreen` | تفاصيل الرحلة | [7](#s7)، [8](#s8) |
| خريطة الشوارع (اختيارية) | `StreetTileService` | مسار الرحلة | [8](#s8)، [11](#s11) |
| استهلاك الوقود | `TripFuelConsumptionCalculator` | تفاصيل الرحلة | [7](#s7) |
| العداد ومزامنته وتعارضاته | `OdometerSynchronizationService` | مركز الصيانة | [7](#s7)، [16](#s16) |

### الذكاء الاصطناعي والتقارير

| الميزة | الاسم التقني | أين تظهر | الشرح |
|---|---|---|---|
| تحليل الأكواد | `DtcAnalysisService` | الأعطال، الفحص الشامل | [14](#s14) |
| المساعد الذكي للمركبة | `VehicleAssistantController` | تبويب المساعد، شريط الرئيسية | [14](#s14) |
| التحليل الذكي للجلسات | `submitMultiSessionAnalysis` | الأدوات | [14](#s14) |
| تحليل السجل المحفوظ | `RecordAiAnalysisService` | تفاصيل الجلسة؛ غير موصول | [14](#s14) |
| تقارير PDF | `ReportService` | مركز التقارير | [7](#s7) |

### المزامنة والإعدادات

| الميزة | الاسم التقني | أين تظهر | الشرح |
|---|---|---|---|
| صندوق الإرسال المؤجل | `PendingSubmissionQueue` | حالة المزامنة | [16](#s16) |
| المظهر وتقليل الحركة والاهتزاز | `setThemeMode` / `AppPolicies` | الإعدادات | [4](#s4)، [8](#s8) |
| تقليل الحركة أثناء القيادة | `vehicleInMotion` | خفية | [4](#s4) |
| معلومات الصفحة | `PageInformationButton` | معظم الصفحات | [8](#s8) |
| الحساب وتسجيل الدخول | `AuthController`، `AccountScreen` | عند الفتح، ثم الإعدادات | إلزامي منذ 2026-12-17. [تقرير التنفيذ](AUTHENTICATION_AND_FLEET_MANAGEMENT_IMPLEMENTATION_REPORT.md) |
| إدارة الأسطول | `FleetController`، `FleetHomeScreen` | الأدوات ← «الأسطول» | تنتظر الخادم. الأدوار في [FLEET_ROLES_AND_PERMISSIONS.md](FLEET_ROLES_AND_PERMISSIONS.md) |

<a id="s7"></a>

## 7. شرح الميزات وسير عملها

### مفاهيم مشتركة لخدمات المجال

| المفهوم | المعنى |
|---|---|
| هوية المركبة | `vehicle:<serverId>` هي مفتاح العزل في كل المخازن. سجل الصحة وحده يقبل هويات أدنى: `vin:`، `profile:`، `adapter:` |
| `LiveSample` | لقطة قراءة حية: وقت UTC وخريطة `key → num`. تغذي الرحلات وخط الأساس والتنبيهات والعداد من مكان واحد: `AppController._onLiveSample` (`lib/controllers/app_controller.dart:5635`) |
| القيمة المجهولة | تبقى `null`. لا تُستبدل بصفر أو قيمة افتراضية في الرحلات والعداد والصيانة والصحة |
| حقن الاعتماديات | كل مخزن يقبل `preferencesLoader`، ومعظم الخدمات تقبل `clock`، للاختبار |

### خط المراقبة الحية

```mermaid
sequenceDiagram
  participant T as VehicleMonitor
  participant C as AppController
  participant S as DiagnosticScanService
  participant B as BleObdService
  participant E as LiveAlertEvaluator
  participant A as SensorAnomalyTracker
  participant N as NotificationCenter
  T->>T: sensorTick بعد الفاصل المتكيّف
  alt عملية حصرية جارية
    T->>T: إعادة المحاولة بعد 5 ث
  else متاح
    T->>C: sampleSensors ثم _liveTick
    C->>S: readLiveValues (أولوية منخفضة)
    S->>B: OBD 01xx حتى 5 PIDs في الطلب على CAN
    B-->>S: رد خام
    S-->>C: قيم هذه الدورة فقط
    C->>C: _ingestLiveValues ثم _onLiveSample
    C->>E: evaluateDetailed
    E-->>C: مرشحون + متعافية + محتملة
    C->>N: resolveCondition للمتعافية
    C->>A: ingest
    A-->>C: مرشحون بمعرّف الحلقة
    C->>N: postAll
    C->>C: رحلة + خط أساس + عداد + موقع GNSS
  end
```

**البدء والإيقاف.** `_syncLiveCollection` (`app_controller_monitoring.dart:417`) يشغّل الجمع تلقائياً حين تتحقق كل الشروط: مركبة مسجّلة بـ VIN صالح، والمراقب يعمل للمركبة نفسها، وتفضيل `sensorMonitoring` مفعّل، و`canDiagnose`، ومركبة مدعومة. ولا يحتاج ذلك إلى فتح شاشة. أما `monitorableVehicle` فيعود `null` إن أبلغ الجهاز أن ECU لا تستجيب أو أنه في الاستعداد.

**الفاصل المتكيّف** (`app_controller.dart:5335`):

| الجهاز والبروتوكول | في الواجهة | في الخلفية |
|---|---|---|
| فيرموير v2 مع CAN | 2 ث | 5 ث |
| فيرموير v2 بلا CAN (K-Line أو J1850) | 4 ث | 8 ث |
| فيرموير قديم | 5 ث | 10 ث |

الفاصل يُحسب من نهاية الدورة السابقة، فتضاف إليه مدة الأوامر نفسها.

**تدرّج PIDs في v2** (`:5405-5448`): «سريع» كل دورة (منها PIDs السلامة `04 05 0C 0D 42 5C`)، و«متوسط» كل 3 دورات (ومنها المرفوعة `2F 0A 23 33 46`)، و«بطيء» كل 10، و«مرة» في الدورة الأولى. المفضلة تُقرأ أيضاً في الدورات الزوجية. وجهد المحوّل `BATT` يُقرأ في **الدورات الزوجية فقط** (`:5457`). الفيرموير القديم يقرأ RPM والسرعة وحرارة التبريد و`BATT` كل دورة ولا شيء غيرها.

**التراجع عن PIDs الصامتة** (`:5471`): بعد 5 إخفاقات متتالية يُؤجَّل PID لمدة 5 دقائق ثم 10 حتى 30 دقيقة، وأي رد يعيده فوراً. وإن لم تُعلن المركبة أي PID تُعاد محاولة الاكتشاف كل 15 ثانية.

**التواصل مع ECU**: ثلاث دورات متتالية بلا أي قيمة من ECU تجعل `_ecuCommunicating = false`؛ جهد المحوّل وحده لا يُحتسب (`:3432-3438`). والقراءة «قديمة» بعد 12 ثانية (`liveStaleAfter`).

**الذاكرة**: `LiveValue` يحتفظ بـ 300 نقطة لكل حساس، وسجل التصحيح 200 رسالة، وقراءات الصحة 4000، وعينات التسجيل 7200. كلها محدودة.

**نقاط التفرع في `_onLiveSample`** (`:5635`): `tripLog`، ثم `baseline`، ثم التقييم والتنبيهات، ثم فحص الانحراف، ثم قراءة العداد `01A6`. التقييم يعمل فقط حين تبدأ الهوية بـ `vehicle:`.

### الفحص التلقائي للأعطال

**المُشغّل**: `VehicleMonitor.dtcTick` كل 60 ثانية. مؤقتات أحادية متسلسلة وعلم `_dtcInFlight` يمنعان التداخل.
- **القراءة** (`app_controller_monitoring.dart:514`): فيرموير v2 يقرأ الأوضاع `03` و`07` و`0A` بأولوية منخفضة. الفيرموير القديم يقرأ `03` ثم `DTCS?` عند الفشل بمهلة 14 ثانية لكل أمر، فيعطي المخزّن فقط. لا يُرسل أي أمر مسح.
- **كشف التغيّر**: `diffDtcSnapshots` (`lib/services/dtc_change_detector.dart:136`) يقارن بآخر لقطة محفوظة للمركبة. ترتيب القوة: دائم، ثم مؤكد أو مخزّن (بالرتبة نفسها)، ثم معلّق. لا تُحفظ جلسة ولا يُرسل شيء إن لم يتغير شيء.
- **عند التغيّر** (`:562-673`)، بالترتيب: تنبيه الحرج محلياً فوراً، ثم تنبيه تصاعد الحالة، ثم حل تنبيهات الأكواد المختفية، ثم تحديث القائمة وحفظ الجلسة عبر `_persistDtcScan`، ثم إدراج الجلسة في صندوق الإرسال، ثم طلب التحليل المفصّل من `POST /api/analyze/dtc`.
- **الفشل**: يزيد `consecutiveFailures` ويُعرض `lastScanError` في شاشة إعدادات المراقبة، ولا يُحفظ شيء.
- **التخزين**: `vehicle_monitoring_v1.dtc_snapshot.<vehicle>`.
- **الفحص الأول عند الاتصال** مسار منفصل (`:2730`): مرة واحدة لكل هوية، بعد 1.2 ثانية من الاتصال. في v2 هو الفحص الشامل.

### حالة المراقبة المعروضة

`deriveMonitoringStatus` (`lib/models/monitoring.dart:131`) يشتق الحالة بهذا الترتيب: أوقفها المستخدم، ثم البلوتوث غير متصل، ثم لا مركبة مسجّلة، ثم مركبة غير مدعومة، ثم VIN غير مطابق، ثم ECU لا تستجيب، ثم الخلفية غير متاحة، ثم «متوقفة» إن لم ينجح أي نشاط خلال 150 ثانية، وإلا «نشطة».

| التفضيل (`MonitoringPreferences`) | الافتراضي |
|---|---|
| `autoDtcScan`، `sensorMonitoring`، `backgroundMonitoring`، `systemNotifications`، `sound`، `vibration` | مفعّلة كلها |
| `minSystemSeverity` | `medium` |
| `reminderInterval` | 10 دقائق (الخيارات: معطّل، 5، 10، 15، 30) |
| `vehicleThresholds` | فارغة |

تُحفظ في `vehicle_monitoring_v1.preferences`، وبجانبها `server_thresholds` و`ai_reference` و`known_vehicles`. ترتيب مصادر الحدود: المستخدم، ثم الخادم (المصنّع)، ثم مقترح الذكاء الاصطناعي، ثم العامة (`monitoring.dart:317`). مقترح الذكاء الاصطناعي يأتي من الخادم فقط، ويُطلب مرة كل 30 يوماً كحد أقصى، ولا يستطيع إرخاء حدود السلامة إلا بهامش صغير ولا يمس حدود الوقود (`local_alert_rules.dart:231`).

### جدول قواعد التنبيه الكامل

المقيّم `LiveAlertEvaluator` في `lib/services/local_alert_rules.dart` ويضم 26 قاعدة حية. «قراءات» تعني لقطات **متتالية**: لقطة لا تحمل القيمة تُصفّر العدّاد (السطر 694). التعافي يتطلب 3 قراءات متتالية على الجانب الآمن. كل الحدود عامة وليست مواصفات المركبة.

العمود الأخير يبيّن هل تستطيع القاعدة أن تنطلق فعلاً مع نمط القراءة في فيرموير v2 (انظر المشكلة CORE-1).

| الحالة | القاعدة | الدخول | الخروج | قراءات | الخطورة | تعمل مع v2؟ |
|---|---|---|---|---|---|---|
| `coolant` | فوق المعتاد | ≥ 105°م | < 101 | 3 | متوسط | نعم |
| `coolant` | مرتفع | ≥ 112°م | < 108 | 3 | مرتفع | نعم |
| `coolant` | حرج | ≥ 120°م | < 116 | 2 | حرج | نعم |
| `coolant_rise` | ارتفاع سريع | +8°م خلال 60 ث والنافذة كلها ≥ 95 وآخر 3 غير متناقصة | < 2.7°م | 3 | مرتفع | نعم |
| `coolant_sensor` | حساس معطوب محتمل | ≤ −39.5°م و RPM > 0 | > −39 | 3 | متوسط | نعم |
| `thermostat` | لا يبلغ حرارة التشغيل | دوران ≥ 15 دقيقة والحرارة < 70 والخارج > −15 أو مجهول | ≥ 75 | 3 | منخفض | نعم |
| `battery_resting` | جهد سكون منخفض | < 11.8 فولت و RPM غائب أو 0 | ≥ 12.1 | 3 | متوسط | **لا** |
| `battery_resting` | جهد سكون حرج | < 11.0 فولت | ≥ 11.3 | 3 | مرتفع | **لا** |
| `charging_low` | شحن ضعيف | < 13.0 فولت و RPM ≥ 600 | ≥ 13.3 | 3 | مرتفع | **لا** |
| `voltage_high` | جهد زائد | > 15.2 فولت و RPM ≥ 600 | ≤ 14.9 | 3 | مرتفع | **لا** |
| `voltage_fluctuation` | تذبذب الشحن | مدى ≥ 1.5 فولت و≥ 3 انعكاسات في 60 ث بعد 30 ث دوران و≥ 6 نقاط | < 0.6 | 1 | متوسط | فقط إن لم تدعم المركبة PID 42 |
| `fuel` | وقود منخفض | ≤ 15٪ | > 18 | 3 | متوسط | **لا**، إلا إن كان الوقود في المفضلة |
| `fuel` | وقود حرج | ≤ 7٪ | > 10 | 3 | مرتفع | كالسابق |
| `fuel_drop` | هبوط غير طبيعي | ≥ 15 نقطة خلال 5 دقائق (وسيط آخر 3) | < 5 | 1 | متوسط | ينطلق، ولا يُسجَّل تعافيه |
| `oil_temp` | زيت مرتفع | ≥ 135°م | < 130 | 3 | مرتفع | نعم |
| `oil_temp` | زيت حرج | ≥ 150°م | < 145 | 2 | حرج | نعم |
| `rpm_over` | دوران مفرط | ≥ 6500 | < 6200 | 2 | مرتفع | نعم |
| `idle_high` | خمول مرتفع | ≥ 1400، سرعة 0، حرارة ≥ 70 | < 1100 | 5 | متوسط | نعم |
| `idle_unstable` | خمول غير مستقر | مدى ≥ 400 في 60 ث و≥ 5 نقاط | < 150 | 1 | متوسط | نعم |
| `fuel_pressure` | ضغط وقود صفر | ≤ 0 و RPM ≥ 600 | > 0 | 3 | مرتفع | **لا**، إلا إن كان في المفضلة |
| `fuel_pressure_unstable` | ضغط متذبذب | معامل اختلاف ≥ 0.25 في خمول ساخن و≥ 8 نقاط في 60 ث | < 0.10 | 1 | منخفض | على CAN غالباً؛ لا على البروتوكولات البطيئة |
| `fuel_trim_lean` | خليط فقير | LTFT ≥ +15٪ | < 10 | 5 | متوسط | **لا** |
| `fuel_trim_lean` | فقير شديد | LTFT + STFT ≥ +25٪ | < 15 | 5 | مرتفع | **لا** |
| `fuel_trim_rich` | خليط غني | LTFT ≤ −15٪ | > −10 | 5 | متوسط | **لا** |
| `fuel_trim_rich` | غني شديد | LTFT + STFT ≤ −25٪ | > −15 | 5 | مرتفع | **لا** |
| `maf_relation` | تدفق هواء صفري والمحرك يدور | ≤ 0.5 غ/ث و RPM ≥ 600 | > 1.5 | 3 | متوسط | **لا**، إلا إن كان MAF في المفضلة |

قواعد بلا عدّاد ثابت في `_LiveRule`:

| الحالة | الشرط | الخطورة |
|---|---|---|
| `frozen:<key>` | ثبات تام 90 ث مع تغيّر RPM بمقدار ≥ 600، للمفاتيح: MAF، MAP، الخانق، الحمل، STFT، O2 B1S1 | منخفض |
| `data_quality:<key>` | 3 قراءات خارج النطاق الفيزيائي (`plausibleRanges`، السطر 585) | منخفض |
| `baseline:<key>` | \|z\| ≥ 4 في 5 لقطات، بمرجع ≥ 60 عينة من الجامع و≥ 30 عينة ويومين من المقيّم؛ الخروج \|z\| < 2 | متوسط |

ترشيح القراءات: القفزة الأكبر من 25°م (تبريد أو زيت) أو 4 فولت أو 30٪ وقود خلال 15 ثانية لا تُحتسب، وتصبح مرجع المقارنة التالية. والفجوة الأكبر من 30 ثانية تُصفّر العدّادات.

قواعد الأحداث (`LocalAlertRules`، السطر 2045 فما بعد):

| الحدث | الخطورة | المُشغّل |
|---|---|---|
| عطل جديد | حسب `DtcAlertClassifier`، والافتراضي متوسط | `_postDtcScanAlerts` |
| عطل متكرر | حسب التصنيف، ولا يقل عن متوسط | `_postDtcScanAlerts` |
| عطل حرج | حرج | التصنيف المحلي (`P0217`، `P0218`، `P0524`) أو نتيجة الخادم (وصف حرج أو ≥ 85٪، `isCriticalFault`) |
| تصاعد الحالة | لا يقل عن متوسط | الفحص التلقائي فقط |
| صيانة متأخرة أو حان موعدها / قادمة | متوسط / منخفض | كل تغيّر في مركز الصيانة |
| انقطاع الجهاز غير المقصود | منخفض | `status` |
| فقدان الاتصال بالمركبة | متوسط | انتقال الرابط من نشط إلى لا استجابة أو استعداد |
| انخفاض درجة الصحة | متوسط عند ≥ 10 نقاط، مرتفع عند ≥ 20 | `refreshRemoteHealthScore` |

الكود المعلّق يُخفَّض درجة واحدة (`dtc_classifier.dart:355`). والدالتان `LocalAlertRules.abnormalReading` و`LocalAlertRules.baselineDeviation` معرّفتان ولا يستدعيهما أي كود إنتاجي.

### دورة حياة شذوذ الحساس

`SensorAnomalyTracker` (`lib/services/sensor_anomaly_tracker.dart`) لا يكتشف شيئاً؛ يحوّل ناتج المقيّم إلى حلقات.

| الحالة | متى | السلوك |
|---|---|---|
| `potential` | بدأ العدّ ولم يكتمل | في الذاكرة فقط؛ تظهر «قيد المراقبة» |
| `confirmed` | أول مرشّح مؤكد | سجل جديد وإشعار |
| `persistent` | بعد 5 دقائق من التأكيد | لا إشعار جديد |
| `escalated` | مرشّح بخطورة أعلى للحالة نفسها | إشعار جديد |
| `recovered` | غابت الحالة عن `activeConditions` | يُحل الإشعار ويُفرَّغ سجل التهدئة |

سجل واحد لكل حلقة يُحدَّث في مكانه. الحد 100 سجل لكل مركبة ولا يُحذف المفتوح. المفتاح `sensor_anomalies_v1.<vehicle>`. المزامنة عند كل تغيّر بنيوي، وإلا مرة في الدقيقة كحد أقصى لكل سجل. سجلات الأجهزة الأخرى تُجلب مرة لكل مركبة في الجلسة وتُعلَّم «متعافية» إن كانت مفتوحة. وعند إعادة الاتصال تُعاد الحالات غير المحلولة إلى النشاط عبر `markActive` حتى يثبت تعافيها بقراءات جديدة.

ربط الأكواد بالحساسات (`kDtcSensorConditions`، `dtc_classifier.dart:73`) يمنع تنبيهين لحدث واحد، مثل `P0217` مع حرارة التبريد.

### الانحراف التدريجي عن خط الأساس

`detectBaselineDrift` (`local_alert_rules.dart:1974`) يقارن متوسط نافذة الجمع الحالية بآخر مرجع **مُرسل بنجاح**. الخطورة منخفضة دائماً.

الشروط المسبقة كلها لازمة:
1. أن يكون المستخدم قد أرسل نافذة جمع من شاشة خط الأساس ونجح الإرسال (`baseline_controller.dart:362`، والاستدعاء الوحيد من `baseline_screen.dart:953`). قبل ذلك يكون `lastSubmittedReference` فارغاً ولا تنتج القاعدة شيئاً، فهي **تعتمد على الخادم**.
2. 100 عينة على الأقل في الطرفين للمجموعة نفسها (حساس، ظرف تشغيل، طقس).
3. يومان مختلفان على الأقل في المرجع، وانحراف معياري أكبر من صفر.
4. انزياح المتوسط ≥ 2.5 انحراف معياري.

ظروف التشغيل يصنّفها `OperatingConditionClassifier` (`lib/services/operating_condition.dart`): بارد < 40°م، إحماء < 70°م، حمل مرتفع عند حمل ≥ 70٪ أو خانق ≥ 60٪، خمول عند سرعة ≤ 0.5 وRPM ≤ 1200، تسارع عند ±1 م/ث²، سير ثابت عند ≥ 20 كم/س. التسارع لا يُحسب إن زاد الفارق بين لقطتين على 10 ثوانٍ، ولذلك لا يُصنَّف «السير الثابت» غالباً في الخلفية مع الفيرموير القديم (فاصل 10 ثوانٍ مضافاً إليه زمن الأوامر).

### مركز الإشعارات

```mermaid
flowchart TD
  Src["قواعد حية / فحص أعطال / صيانة / اتصال"] --> Post["post / postAll"]
  Post --> Chk{"_suppressionReason"}
  Chk -->|"النوع معطّل"| Drop["يُهمل"]
  Chk -->|"المعرّف مكرر"| Drop
  Chk -->|"الحالة قائمة بخطورة مساوية أو أعلى"| Drop
  Chk -->|"حالة مرتبطة قائمة"| Drop
  Chk -->|"داخل فترة التهدئة"| Drop
  Chk -->|"أكثر من 5 غير حرجة في 10 دقائق"| Drop
  Chk -->|"مقبول"| Save["القائمة + الحفظ"]
  Save --> Posted["posted"]
  Posted --> Disp["AlertDispatcher"]
  Posted --> Out["صندوق الإرسال: notification"]
  Disp -->|"الخطورة ≥ الحد"| Sys["إشعار النظام"]
  Disp -->|"في الواجهة و≥ متوسط"| App["_BootShell: شريط واهتزاز"]
  Save --> Banner["لافتة الحرج الثابتة"]
  Srv["الخادم: getNotifications"] --> Ing["ingestBackend"] --> List["القائمة فقط"]
  Act["قراءة / إقرار / حل"] --> Chg["changed"]
  Chg --> Cancel["إلغاء إشعار النظام"]
  Chg --> OutS["صندوق الإرسال: notificationState"]
```

| الخاصية | القيمة | الموقع |
|---|---|---|
| الحد الأقصى للسجل | 300 إشعار، الأحدث يبقى | `notification_center.dart:32` |
| حد المعدّل | 5 غير حرجة لكل مركبة خلال 10 دقائق؛ الحرج يتجاوزه | `:33-34, 408-413` |
| التهدئة | أعطال 6 س؛ حساسات 30 د؛ صيانة ودرجة صحة وخط أساس 24 س؛ اتصال 10 د | `:49-74` |
| المعرّفات المحذوفة من الخادم | 500 | `:35` |
| مفاتيح التخزين | `vehicle_notifications_v1.items`، `.preferences`، `.dedupe`، `.dismissed_backend_ids` | `:39-43` |
| JSON تالف | يُنسخ إلى `<key>.corrupt_backup` ويُعرض `loadIssue` | `:287-305` |
| فشل التخزين | يعمل في الذاكرة ولا يكتب | `:198-211` |

**المزامنة.** الإرسال عبر صندوق الإرسال للتنبيهات المحلية وحالاتها. والاستقبال بـ `refreshBackendNotifications` (`app_controller.dart:4953`) عند تبديل المركبة وبعد الفحص الشامل فقط، بلا استطلاع دوري. تنبيهات الخادم تدخل القائمة دون إشعار نظام أو شريط، لأن `ingestBackend` لا يبث `posted`. وحالة القراءة الواردة من الخادم لإشعار موجود لا تُطبَّق (السطر 492).

**التسليم** (`lib/services/alert_dispatcher.dart`): إشعار النظام للخطورة ≥ `minSystemSeverity`، وتذكير للمرتفع والحرج المحلي غير المُقرّ به كل 10 دقائق وبحد 3 مرات. عند القراءة يُلغى إشعار النظام إلا للحرج النشط.

**داخل التطبيق** (`main.dart:159-255`): شريط 6 ثوانٍ للمتوسط فأعلى، وأثناء حركة المركبة للمرتفع فأعلى. اهتزاز قوي للحرج ومتوسط للمرتفع، بشرط تفعيل الاهتزاز في التطبيق وفي تفضيلات المراقبة. والحرج النشط له `MaterialBanner` ثابت بزرّي «عرض التفاصيل» و«تم الاطلاع».

#### الأصوات والاهتزاز

| القناة على Android | متى | الصوت | الاهتزاز |
|---|---|---|---|
| `ds_alert_critical_v1` | حرج والصوت مفعّل | `drivescope_critical.wav` | 700/250/700/250/1100 مللي ثانية |
| `ds_alert_warning_v1` | غير حرج والصوت مفعّل | `drivescope_warning.wav` | 300/200/300 |
| `ds_alert_vibrate_v1` | الصوت معطّل والاهتزاز مفعّل | لا | 300/200/300 |
| `ds_alert_silent_v1` | كلاهما معطّل | لا | لا |

على iOS تُنسخ ملفات الصوت من `assets/sounds/` إلى `Library/Sounds` عند أول تشغيل (`system_notifier.dart:231`). الحرج يطلب مستوى `timeSensitive` ولا يوجد ملف استحقاقات في المشروع، فيُتوقع أن يعامله iOS كتنبيه عادي (كما يذكر تعليق الكود، ولم يُختبر).

### العمل في الخلفية

**Android.** `ForegroundServiceMonitorHost` (`lib/services/background_monitor_host.dart`) يشغّل خدمة أمامية من نوع `connectedDevice` (رقم 4711، قناة `ds_monitoring_v1` منخفضة الأهمية) مع قفل تشغيل جزئي وبلا قفل Wi-Fi. لا isolate ثانٍ: المؤقتات نفسها تستمر لأن العملية حيّة. لا تشغيل بعد إقلاع الهاتف، وتتوقف عند إزالة التطبيق من القائمة الأخيرة (`stopWithTask`).

تبدأ حين تتحقق كل الشروط (`app_controller_monitoring.dart:1009`): تفضيل الخلفية مفعّل، ومراقبة مفعّلة، ومركبة مسجّلة مدعومة، ولا فصل مقصود، واتصال قائم أو انقطاع أقل من 10 دقائق، والمراقب يعمل أو الخدمة تعمل أصلاً. طلبات المزامنة متسلسلة بـ `_backgroundSyncBusy`.

**iOS.** `supported = false`. لا يوجد `UIBackgroundModes` في `ios/Runner/Info.plist`، فيُعلَّق التطبيق بعد خروجه من الواجهة، وتعرض الواجهة «المراقبة في الخلفية غير متاحة». وعند العودة تُستأنف المراقبة وإعادة الاتصال فوراً.

**دورة الحياة** (`onAppLifecycleChanged`، السطر 181): مغادرة الواجهة تحفظ وقت النشاط والرحلة الجارية ونقاط المسار. والعودة تعيد تقييم المراقبة، وتحاول إعادة الاتصال، وتزامن الصندوق، وتسحب العداد. حالة `inactive` لا تُعدّ خلفية.

### رسالة العودة بعد الغياب

**الاسم التقني**: `UserLastActiveTracker` و`WelcomeBackMessageService`، وتعرضها `smart_welcome_back_card.dart`.
- **الآلية**: يُحفظ وقت آخر نشاط عند الفتح والمغادرة واللمس (مرة في الدقيقة كحد أقصى). عند العودة بعد 48 ساعة تُنشأ `WelcomeBackReturn`. الغياب الطويل 7 أيام. رجوع ساعة الجهاز للخلف لا يُنتج رسالة.
- **الرسالة**: قوالب ثابتة بلا ذكاء اصطناعي، بالعربية أو الإنجليزية، تُختار حسب ثمانية سيناريوهات (بلا مركبة، صيانة متأخرة، صيانة قادمة، لا عداد، عداد تلقائي، غياب طويل، مواصفات ناقصة، عام).
- **القيود**: لا تظهر مع تنبيه حرج، أو أثناء الحركة أو الفحص، أو قبل اكتمال تحميل بيانات المركبة.
- **التخزين**: `user_activity_v1.last_active` و`user_activity_v1.welcome_variation`.

### الرحلات: التسجيل التلقائي

**الاسم التقني:** `TripLogController` (المنسّق)، `TripRecorder` (الحساب الصِرف)، `TripDisconnectHandler` (فقد التواصل)، `TripStore` (التخزين).
**الغرض:** تحويل القراءات الحية إلى ملخص رحلة واحد دون اختراع قيم للفترات غير المرصودة.

| الملف | أهم الأصناف والدوال |
|---|---|
| `lib/services/trip_log_controller.dart` | `load`، `onLiveSample`، `startTrip`، `stopTrip`، `onDeviceConnected`، `onConnectionLost`، `onDtcCodes`، `onAbnormalReading`، `flush`، `deleteTrip`، `removeDeletedTrip`، `_finalize`، `_recoverInterrupted` |
| `lib/services/trip_recorder.dart` | `start`، `addSample`، `shouldAutoEnd`، `preview`، `stop`، `assessCompleteness`، `toSnapshot`، `fromSnapshot`؛ الداخليان `_Integrator` و`_TripState` |
| `lib/services/trip_disconnect_handler.dart` | `seen`، `stop`، `confirmedBefore` |
| `lib/services/trip_fuel_consumption_calculator.dart` | `TripFuelConsumptionCalculator.calculate` |
| `lib/data/trip_store.dart` | `loadTrips`، `saveTrip`، `deleteTrip`، `saveInProgress`، `loadInProgress`، `quarantineInProgress`، `clearInProgress` |
| `lib/models/trip.dart` | `TripSummary`، `TripCompleteness`، `TripEndReason`، `TripMethods`، `TripTotals` |

**التوصيل:** ينشئه `AppController` عند `lib/controllers/app_controller.dart:249` مع `alwaysAutoRecord: true`، ويربط `onTripCompleted` و`onFinalizing` و`onTripDeleted`.

#### سلوك التسجيل الحالي (تغيّر في 2026-12-16)

- **التسجيل تلقائي دائماً.** `alwaysAutoRecord` يتجاوز المفتاح المحفوظ `trip_log_v1.auto_record` (`lib/services/trip_log_controller.dart:152`). لم تعد الواجهة تستدعي `setAutoRecord`؛ الدالة والمفتاح باقيان للتوافق فقط.
- **المسار يُسجَّل دائماً** (`alwaysOn: true`، `lib/controllers/app_controller.dart:275`). الموافقة القديمة `trip_route_v1.consent` تُقرأ ولا تؤثر.
- **كل رحلة انتهت ببيانات كافية مكتملة.** الفجوات والانقطاع تبقى ملاحظات في `completenessReasons`. الرحلات المحفوظة سابقاً بقيمة `partial` تُقرأ `complete` (`lib/models/trip.dart:356`)، فلا ينتج الكود الحالي قيمة `partial` إطلاقاً.
- **حذف الرحلة لا ينقص العداد** (التفاصيل في قسم العداد).
- زر «بدء رحلة يدوياً» ما زال في شاشة الرحلات ويستدعي `startTrip`.

#### آلية العمل

1. تصل لقطة إلى `onLiveSample`. لقطة لا تحوي إلا جهد البطارية تُتجاهل، لأن منفذ OBD يبقى مغذّى والمفتاح مطفأ (`lib/services/trip_log_controller.dart:288`).
2. تبدأ الرحلة عند أول لقطة فيها `rpm > 0`، إن كان المتحكم جاهزاً (`ready`) ولم يكن البدء مكبوتاً بإيقاف يدوي سابق.
3. عند البدء تُثبَّت آخر قراءة عداد ومصدرها ونوع الوقود، وتُحفظ لقطة أولى.
4. كل لقطة تُكامَل، وتُحفظ لقطة الرحلة الجارية كل 15 ثانية (`persistEvery`)، ومع كل كود عطل أو قراءة غير طبيعية، وعند مغادرة التطبيق للواجهة.
5. تنتهي الرحلة بأحد الأسباب أدناه. يُحفظ الملخص وتُمسح اللقطة الجارية في طابور واحد، ثم يُرفق ملخص المسار ويُحفظ مجدداً، ثم يُستدعى `onTripCompleted`.
6. `AppController._onTripCompleted` (`lib/controllers/app_controller.dart:4360`) يطبّق المسافة على العداد، ويضيف الرحلة إلى صندوق الإرسال إن لم تكن «غير كافية» وكانت هوية المركبة مسجّلة.

| سبب الانتهاء `TripEndReason` | المشغّل | وقت النهاية المعتمد |
|---|---|---|
| `engineOff` | `rpm == 0` متصل 60 ثانية (`engineOffFor`) | أول لقطة `rpm == 0`؛ لا تُحسب فترة الانتظار |
| `userStopped` | زر «إنهاء الرحلة» | الآن. يُكبت البدء التلقائي حتى يُرصد توقف المحرك أو يتصل الجهاز من جديد |
| `deviceDisconnected` | فصل المستخدم الجهاز | آخر لقطة |
| `connectionLost` | انقطاع الجهاز المفاجئ، فوراً | آخر لقطة |
| `ecuConnectionLost` | صمت دقيقتين والجهاز متصل | آخر لقطة |
| `appClosed` | استعادة رحلة من جلسة سابقة | آخر لقطة محفوظة |
| `unknown` | تبديل المركبة أثناء الرحلة | آخر لقطة |

الصمت أثناء الفحص أو أمر يدوي لا يُعد انقطاعاً (`isSilenceExcused`). صمت السيارة أقل من دقيقتين والجهاز متصل يبقى فجوة داخل الرحلة نفسها. انقطاع الجهاز نفسه يُنهي الرحلة فوراً (قرار المالك، 2026-12-16)، وعودته والمحرك يعمل تبدأ رحلة جديدة.

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Recording: "rpm > 0 أو بدء يدوي"
    Recording --> Recording: "لقطة جديدة، تكامل ثم حفظ كل 15 ث"
    Recording --> EngineOff: "rpm == 0"
    EngineOff --> Recording: "rpm > 0"
    EngineOff --> Finalizing: "60 ث متصلة (engineOff)"
    Recording --> Silent: "لا قراءة من المركبة"
    Silent --> Recording: "عودة خلال أقل من دقيقتين (فجوة)"
    Silent --> Finalizing: "دقيقتان (ecuConnectionLost)"
    Recording --> Finalizing: "إنهاء يدوي، انقطاع الجهاز، تبديل المركبة"
    Recording --> Killed: "إغلاق التطبيق"
    Killed --> Finalizing: "التشغيل التالي، _recoverInterrupted (appClosed)"
    Finalizing --> Saved: "saveTrip ثم clearInProgress"
    Saved --> Enriched: "ملخص المسار وحفظ ثانٍ"
    Enriched --> Published: "onTripCompleted، العداد وصندوق الإرسال"
    Published --> Idle
```

#### الحسابات

| القيمة | القاعدة |
|---|---|
| المسافة | تكامل شبه منحرف للسرعة: `Σ (v1+v2)/2 × Δt ÷ 3,600,000` (Δt بالمللي ثانية). لا يُكامَل فاصل أكبر من 10 ثوانٍ (`maxGap`)، ويزيد `gapCount` |
| متوسط السرعة | تكامل السرعة ÷ الزمن المغطى (يشمل التوقف) |
| الحركة / الخمول / تشغيل المحرك | سرعة > 0.5 كم/س / `rpm>0` وسرعة ≤ 0.5 / `rpm>0`. تُنسب كل فترة إلى اللقطة الأولى منها |
| الوقود المستهلك | تكامل PID `015E` فقط |
| تقدير الوقود | فقط إن غاب `015E` كلياً: كتلة هواء MAF ÷ 14.7 ÷ (0.745 × 1000). يُعلَّم `maf_stoich_gasoline` |
| مستوى الخزان | وسيط أول 5 وآخر 5 قراءات من PID `012F`؛ ارتفاع 8 نقاط فوق الأدنى = تزوّد بالوقود |
| عداد البداية | قراءة ECU خلال 10 ثوانٍ من البداية أولاً، وإلا آخر قراءة معروفة بمصدرها |
| عداد النهاية | قراءة مؤكدة عمرها ≤ 60 ثانية وأُخذت أثناء الرحلة، أو قراءة ECU قرب النهاية، وإلا البداية + المسافة (`estimated`) |
| الاكتمال | «غير كافية» إن كانت أقل من 3 لقطات أو 30 ثانية؛ غير ذلك «مكتملة». تغطية < 90% ملاحظة فقط |

حدود قبول القيم: `rpm` 0–20000، السرعة 0–300، معدل الوقود 0–3300، MAF 0–700، التبريد −60 إلى 250، العداد 0–10,000,000. ما خارجها يُعامل كغير موجود. الحد الأقصى 100 كود و50 قراءة غير طبيعية لكل رحلة. اللقطات المكررة أو العائدة زمنياً تُرفض.

`TripFuelConsumptionCalculator`: يعرض لتر/100 كم للرحلات ≥ 1 كم فقط، وحين لا يتجاوز الفرق بين تغطية الوقود وتغطية المسافة 0.15. تقدير MAF مرفوض لغير البنزين والهجين (`fuelTypeNotSuitable`). نسبة الخزان لا تُحوَّل إلى لترات لأن السعة مجهولة.

`TripTotals` يجمع المكتملة ويستثني «غير الكافية»؛ عدّاد `partialCount` صار صفراً دائماً للسبب أعلاه.

#### البيانات والأخطاء والحدود

- **التخزين:** `trip_log_v1.*` (الجدول الكامل لاحقاً). 200 رحلة لكل مركبة؛ الأقدم يُحذف آلياً دون تنبيه.
- **الخادم:** `POST health/vehicles/{v}/trips` (مفتاح التكرار `trip_id`)، `DELETE .../trips/{tripId}`، `GET .../trips?since=`.
- **الشاشات:** `TripsScreen`، بطاقات `lib/screens/trip_details_cards.dart`، `TripRouteScreen`.
- **الأخطاء:** فشل الحفظ يظهر في `error`، والاستعادة والتلف في `warning`. فشل إثراء المسار لا يؤثر في الرحلة المحفوظة.
- **القيود:** تحتاج اتصالاً وقراءة حية فعّالة. المسافة أقل من الحقيقة عند الفجوات. تعتمد على `rpm` وحده للبدء والانتهاء (انظر المشكلة DATA-4). رحلات الأجهزة الأخرى تدخل العداد ولا تظهر في القائمة.

### مسار الرحلة (GNSS)

**الاسم التقني:** `TripRouteTrackingService` + `TripRouteFilter` + `FreematicsGNSSService` + `FileTripRouteStorage`.
**المصدر:** أوامر `LAT` و`LNG` ثم أمر إضافي واحد بالتناوب (`SAT`، `SPD`، `ALT`، `CRS`) من جهاز Freematics. موقع الهاتف غير مستخدم.

1. `AppController._liveTick` يستدعي `poll` بعد قراءة القيم، أثناء رحلة نشطة فقط (`lib/controllers/app_controller.dart:3449`). لا مؤقت مستقل.
2. فاصل 5 ثوانٍ على الأقل بين قراءتين. بعد رد بلا موقع ينتظر 15 ثانية. زوج إحداثيات استغرق أكثر من 1.5 ثانية يُهمل. مهلة كل أمر 2 ثانية بأولوية منخفضة.
3. المرشّح: أول نقطة تُعتمد بعد تغيّر الموقع، لأن الفيرموير يعيد آخر موقع بلا عمره. حركة < 8 م تُتجاهل. قفزة تتطلب > 250 كم/س تُرفض إلا إن أيدتها ثلاث قراءات.
4. يُلحق بالملف كل 10 نقاط أو 30 ثانية، وعند مغادرة التطبيق ونهاية الرحلة. بعد فشل الكتابة يبقى حتى 500 نقطة في الذاكرة.
5. عند الانتهاء يُقرأ الملف، وتُستبعد نقاط ما بعد نهاية الرحلة، ويُحفظ في الرحلة ملخص فقط: `pointCount`، `gapCount`، `source`.

**الفجوة** (`TripRoute.isGap`): أكثر من 30 ثانية **و**150 مترًا، أو أكثر من 150 مترًا بسرعة غير ممكنة. لا يُرسم خط عبرها. القواعد كلها في `TripRoutePolicy` (`lib/models/trip_location.dart:95`).

**الملف:** `<ApplicationSupport>/trip_routes/<base64url(vehicleId)>/<tripId>.jsonl`. كل سطر `[msEpoch, lat, lng, speed, altitude, heading, satellites]`. المعرّف يُتحقق منه بنمط آمن قبل بناء المسار. السطر التالف أو العائد زمنياً يُتجاهل وحده.

**الحذف:** مع حذف الرحلة، أو «حذف كل المسارات» (يمسح أيضاً مربعات الخريطة)، أو حين تبلغ الرحلات 200 فيزال ما لا رحلة له (`retainOnly`).

**الخصوصية:** التطبيق لا يرسل الإحداثيات إلى خادمه ولا إلى المساعد. لكن النسخ الاحتياطي للنظام غير معطّل (المشكلة DATA-3).

### العداد ومزامنته

**الأسماء التقنية:** `OdometerSynchronizationService`، `OdometerConflictResolver`، `TripOdometerUpdateHandler`، `MaintenanceOdometerSyncHandler`، `OdometerLedger`، `OdometerLedgerStore`.
**الفكرة:** العداد = آخر قراءة مؤكدة + مسافات الرحلات التي لم تشملها. يُحسب من المدخلات كل مرة ولا يُزاد تراكمياً، فالتكرار والتأخر والترتيب لا تغيّر النتيجة.

**مصدر العرض الوحيد:** `MaintenanceCenterController.currentOdometer`. الخدمة تكتب فيه قراءة محسوبة واحدة مصدرها `estimated` وملاحظتها `trip-accumulated:<tripId>`.

| المصدر `OdometerSource` | المعنى | الثقة |
|---|---|---|
| `ecu` | PID `01A6` | مرجع |
| `manual` | إدخال المستخدم | مرجع |
| `estimated` | مرجع + رحلات | لا يكون مرجعاً ما دامت توجد قراءة مؤكدة |

PID `0131` (المسافة منذ مسح الأكواد) لا يُعامل كعداد. الحد الأقصى المقبول 2,000,000 كم (`kMaxOdometerKm`).

#### قواعد الحساب (`OdometerConflictResolver`)

1. القراءات المؤكدة بترتيب زمني؛ تصبح القراءة مرجعاً إن لم تكن أقل من المرجع الحالي.
2. القراءة الأقل تصبح مرجعاً فقط إن كانت `manual` ومعها سبب في `note`. الواجهة تفرض اختيار السبب.
3. رحلة **بدأت** قبل وقت المرجع تضيف 0 حتى لو انتهت بعده.
4. الرحلات المتداخلة زمنياً تُحسب مرة واحدة بأطول مسافة.
5. الرحلة المحذوفة **تبقى محسوبة** (`contributions`، `lib/services/odometer_conflict_resolver.dart:61`). تعليق رأس الملف (السطر 16) ما زال يقول العكس.

قبول مسافة الرحلة (`TripOdometerUpdateHandler`): منتهية، لمركبة مسجّلة، ليست «غير كافية»، المسافة > 0 و≤ 3000 كم، المتوسط ≤ 250 كم/س، ولا تنتهي بعد الآن بأكثر من 10 دقائق.

#### ترتيب الكتابة

1. السجل `OdometerLedger` (الرحلات المطبّقة والتدقيق معاً) في مفتاح واحد.
2. القراءة المحسوبة في سجل العداد عبر `setTripEstimate`.
3. صندوق الإرسال. العلم `needsSubmit` يبقى مرفوعاً حتى تنجح الإضافة.

إغلاق التطبيق بين أي خطوتين لا يضاعف المسافة: `catchUp` يعيد معالجة الرحلات المحفوظة عند اختيار المركبة.

```mermaid
sequenceDiagram
    participant T as "TripLogController"
    participant S as "OdometerSynchronizationService"
    participant L as "OdometerLedgerStore"
    participant M as "MaintenanceCenterController"
    participant O as "PendingSubmissionQueue"
    participant B as "الخادم"
    T->>S: "applyTrip(summary)"
    S->>S: "evaluate ثم contributions"
    S->>L: "1) حفظ السجل في كتابة واحدة"
    S->>M: "2) setTripEstimate"
    S->>O: "3) odometer-estimate:vehicleId"
    T->>O: "الرحلة بمعرّف trip_id"
    O->>B: "POST trips ثم POST odometer"
    Note over S,B: "عند اختيار المركبة أو العودة للتطبيق (كل 15 دقيقة على الأكثر)"
    S->>B: "GET maintenance-plan، GET trips?since، GET odometer"
    B-->>S: "قراءات، تغييرات وحذف، قيمة الخادم"
    S->>L: "mergeRemote: الأثر والمؤشر معاً"
    S->>M: "قيمة الخادم + رحلات محلية لا يحسبها"
```

#### قواعد المزامنة والتعارض

| الحالة | السلوك |
|---|---|
| مؤشر الرحلات | أكبر `received_at` من الخادم، محفوظ في السجل مع أثره. أول مزامنة من `1970-01-01`. حتى 50 صفحة × 200 |
| خادم بلا `received_at` | الصفحة الأولى فقط، بلا حذف ولا مؤشر |
| تعديل من جهاز آخر | نسخة الخادم تحل محل المحلية، إلا إن كان إرسال محلي للرحلة نفسها معلّقاً |
| قيمة الخادم `GET .../odometer` | تُعتمد فقط إن كان مرجعها هو المرجع المحلي نفسه، ويُضاف إليها ما لا يحسبه الخادم. `km: null` يُبقي المحلي |
| قراءة ECU أقل من المرجع بأكثر من 1 كم | لا تُسجَّل؛ يُحفظ تعارض واحد ينتظر المستخدم |
| قراءة من الخادم | تُقبل إن وافقت المؤكدة قبلها وبعدها بهامش 1 كم، وليست تقديرية ولا مستقبلية بأكثر من 5 دقائق |
| حل التعارض | «الإبقاء على الحالية» يحفظ توقيعه فلا يظهر ثانية (آخر 50)، أو قراءة يدوية جديدة |
| `409 TRIP_DELETED` | تُحذف الرحلة محلياً بلا رسالة خطأ ويُزال العنصر من الصندوق |
| حذف المستخدم | `removed: true` في السجل، إلغاء الإرسال المعلّق، حذف المسار، ثم `trip-delete:<id>` في الصندوق |

**الموثوقية** (`OdometerReliability`): `unknown`، `confirmed`، `estimated`، و`low` عند إضافة أكثر من 1500 كم، أو أن معظمها من رحلات ناقصة البيانات، أو مرجع أقدم من 90 يوماً، أو مرجع تقديري.

**سجل التدقيق:** 200 سطر؛ كل سطر: القيمة السابقة والجديدة، السبب، المصدر، الرحلة، سبب التصحيح، معرّف الإرسال، تحذير الخادم `ODOMETER_DECREASED`. قراءات ECU خلال 12 ساعة تُدمج في سطر واحد.

**الشاشات:** مركز الصيانة (`_OdometerCard`، `_OdometerDialog`، `_OdometerDecreaseDialog`)، `OdometerSyncStatusIndicator`، `OdometerUpdateHistory`، `TripOdometerSummaryCard`، بطاقة العودة.

**قيود:**
- PID `01A6` من الدرجة `PidTier.once` (`lib/obd_pid_catalog.dart:729`)، فيُقرأ مرة في بداية كل جلسة قراءة حية ما لم يضفه المستخدم للمفضلة. لذلك عداد نهاية الرحلة تقديري في الغالب حتى لو دعمت السيارة القراءة.
- قراءة مؤكدة أُخذت في منتصف رحلة تجعل مسافة تلك الرحلة 0 حتى القراءة التالية (قاعدة 3).

### مركز الصيانة

**الأسماء التقنية:** `MaintenanceCenterController`، `MaintenancePlanner` (منطق حتمي بلا ساعة ولا تخزين)، `MaintenancePlanStore`.
**الغرض:** خطة صيانة لكل مركبة وحساب الاستحقاق بالمسافة أو الزمن، أيهما أقرب.

الفئات وفتراتها المقترحة (كم / شهر). هي قيم عامة وليست جدول الشركة المصنّعة:

| الفئة | الفترة | الفئة | الفترة |
|---|---|---|---|
| `engineOil`، `oilFilter` | 5000 / 6 | `coolant`، `brakeFluid` | 40000 / 24 |
| `airFilter` | 20000 / 24 | `brakeService` | 20000 / 12 |
| `fuelFilter`، `sparkPlugs` | 40000 / 48 | `battery` | — / 12 |
| `cabinAirFilter` | 15000 / 12 | `tireReplacement` | 50000 / 60 |
| `transmissionFluid`، `belts` | 60000 / 60 | `tireRotation` | 10000 / 12 |
| `custom` | يحددها المستخدم | | |

**الحالات** (`MaintenanceDueState`):

| الحالة | بالمسافة | بالزمن |
|---|---|---|
| `upcoming` | المتبقي ≤ الأكبر من 500 كم و10% من الفترة | ≤ 14 يوماً |
| `dueNow` | تجاوز أقل من 2% من الفترة | تجاوز أقل من 3 أيام |
| `overdue` | أكثر من ذلك | 3 أيام فأكثر |
| `unknown` | نقص عداد أو تاريخ آخر صيانة، مع سبب مكتوب | كذلك |

- متوسط المسافة اليومية يحتاج قراءتين غير تقديريتين بينهما 7 أيام على الأقل، ويُستخدم للتاريخ التقديري فقط (حتى 3650 يوماً).
- عداد أقدم من 30 يوماً أو تقديري يضيف تنبيهاً في `reasons`.
- فئة غير مخصصة لا تتكرر في الخطة. التاريخ المستقبلي والفترة غير الموجبة يُرفضان.
- `markServiced` يحدّث البند ثم يضيف `MaintenanceRecord` في سجل الصيانة الموحّد (`vehicle_health_v1...maintenance`). فشل الخطوة الثانية يظهر للمستخدم وتبقى الأولى.
- قراءة بالمصدر نفسه في اليوم نفسه تحل محل الأحدث. السجل محدود بـ 200 قراءة.

**الإشعارات:** أي تغيير يستدعي `_onMaintenanceChanged` (`lib/controllers/app_controller.dart:4326`) فيُقيّم التنبيهات، ويرسل الخطة بعد 5 ثوانٍ هدوء إلى `PUT .../maintenance-plan`.
**القيد المهم:** من رد `GET .../maintenance-plan` يُستخدم `odometerHistory` فقط؛ بنود الخطة لا تُستعاد من الخادم (المشكلة DATA-1).

سجل الصيانة الفعلي والتحقق من الإصلاح في `AppController`: `addMaintenanceRecord` يلتقط الدرجة والأكواد قبل الإصلاح. `verifyMaintenanceRecord` يشترط فحصاً مكتملاً لاحقاً، ثم يحكم: كود جديد أو هبوط > نقطة = `worse`؛ كود اختفى أو ارتفاع > نقطة = `improved`؛ غير ذلك `unchanged`.

### خط الأساس الصحي

**الأسماء التقنية:** `BaselineCollector`، `BaselineController`، `BaselineStore`، ونماذج `lib/models/baseline.dart`.
**توزيع المسؤولية:** التطبيق يجمع ويصنّف ويرسل. إنشاء خط الأساس واعتماده وتحليل الانحراف من عمل الخادم. المقارنة المحلية «أولية» ولا تُعرض كحكم.

#### الجمع

1. تُصنَّف اللقطة بـ `OperatingConditionClassifier`. المؤهل: `idle`، `cruise`، `warmUp`، `coldStart`، `highLoad`.
2. القيم خارج الحدود الفيزيائية (`kBaselinePlausibleRanges`) تُستبعد وتُعدّ.
3. مع وجود أكواد أعطال نشطة تذهب القراءات إلى مجموعة منفصلة، ولا تدخل المرجع السليم.
4. الباقي يُجمَّع لكل **حساس × ظرف × نطاق حرارة خارجية**، دون حفظ القراءات الخام.

عتبات التصنيف: تبريد < 40 = بارد، < 70 = إحماء، حمل ≥ 70% أو خانق ≥ 60% = حمل مرتفع، سرعة ≤ 0.5 و`rpm` ≤ 1200 = خمول، سرعة ≥ 20 بتسارع أقل من 1 م/ث² = سير ثابت. الحرارة الخارجية: < 5 باردة، > 30 حارة.

الحساسات المتتبعة (12): `rpm` (في الخمول فقط)، التبريد، هواء السحب، البطارية، جهد وحدة التحكم، STFT، LTFT، MAF، MAP، الحمل، معدل الوقود، الخانق.

#### الإحصاء (`SensorConditionStats`)

- خوارزمية Welford: `mean += δ/n`، `m2 += δ(x − mean)`. التباين العيّني `m2/(n−1)`. الدمج بخوارزمية Chan.
- يُحفظ أيضاً: الأدنى والأقصى، أول وآخر وقت، آخر 50 جلسة، آخر 60 يوماً.
- تقدّم المجموعة = `min(1, العدد/300) × min(1, الأيام/3)`.
- الاكتمال الكلي = متوسط أفضل تقدّم لكل حساس. حساس ظهر في آخر دفعة وغاب الآن يُحسب صفراً.

| `BaselineLocalStatus` | الشرط |
|---|---|
| `notStarted` | لا لقطة مقبولة |
| `collecting` | أقل من 60 عينة في كل مجموعة |
| `provisional` | مجموعة واحدة ≥ 60 عينة |
| `sufficientForSubmission` | الاكتمال ≥ 0.8 وثلاثة حساسات على الأقل |

#### الإرسال والمقارنة

- `submitNow` يختم النافذة ويبدأ أخرى، ثم يرسل مباشرة إلى `POST .../baseline/collections`، لا عبر الصندوق. النجاح يجعلها `lastSubmittedReference`، والفشل يدمجها مع ما جُمع بعدها بالمعرّف نفسه.
- الإرسال بضغطة المستخدم فقط، ولا يُعاد ضبط المرجع تلقائياً، فلا يصبح التدهور البطيء «طبيعياً».
- `refreshRemote` يجلب `GET .../baseline` ويحفظ آخر نتيجة. نتيجة لمركبة أخرى تُرفض.
- `preliminaryComparison` يتطلب ≥ 60 عينة لنفس الظرف والنطاق، ويعطي نسبة الانحراف و`zScore`. يغذي التنبيهات المحلية وفحص الانحراف التدريجي كل 5 دقائق.
- الحفظ كل 30 لقطة أو 60 ثانية. جلسة جديدة بعد فجوة 10 دقائق. لا مقارنة للقطة أقدم من دقيقتين.

### محرك الصحة والدرجة

**الأسماء التقنية:** `HealthAnalysisEngine` (منطق صِرف)، `LocalHealthRecordRepository`، `VehicleHealthAssessment`. لا يوجد تعلّم آلي ولا تواريخ فشل متوقعة.
**المدخلات:** جلسات الفحص، سجل الأكواد، قراءات الحساسات، سجل الصيانة.
**المشغّل:** `loadHealthData`، وبعد كل دفعة قراءات، وبعد تغيير سجل الصيانة.

#### الدرجة الكلية

`الدرجة = Σ(درجة النظام × وزنه) ÷ Σ(أوزان الأنظمة ذات الدرجة)`. لا درجة إن لم توجد بيانات.

| النظام | الوزن | بداية 100 ثم الخصم | التغطية |
|---|---|---|---|
| المحرك `engine` | 0.27 | كود مرتفع −22، متوسط −14، منخفض −6. مجموع STFT+LTFT: ≥25 −18، ≥15 −10، ≥8 −4 | ربع لكل من: فحص، RPM، تعديل الوقود، حمل أو MAF |
| ناقل الحركة `transmission` | 0.14 | −34 لكل كود `P07/08/09/17/27/28` | 0.30 بعد فحص |
| الفرامل `brakes` | 0.14 | −30 لكل كود C | 0.25 |
| الكهرباء `electrical` | 0.12 | −24 لكل كود U؛ −12 إن كانت البطارية < 70؛ −10 إن اجتمع كودان مع بطارية < 75 | فحص 0.30 + بطارية 0.45 + جهد التحكم 0.25 |
| البطارية `battery` | 0.10 | حسب الجهد (أسفله)؛ اتجاه هابط −8 أو −15 | 0.65 + RPM 0.15 + فحص 0.10 |
| الانبعاثات `emissions` | 0.08 | MIL −20، كل كود −15، كل اختبار غير مكتمل −3 حتى −15 | فحص 0.30 + MIL 0.30 + جاهزية 0.25 |
| الحساسات `sensors` | 0.07 | −12 لكل شذوذ مسجّل في نظام الحساسات | الحساسات ذات 3 قراءات ÷ 6 |
| التبريد `cooling` | 0.05 | كود −25؛ ≥110 −35، ≥105 −22، ≥100 −8؛ زيت > 125 −15 | تبريد 0.55 + زيت 0.20 + فحص 0.15 |
| الهيكل `body` | 0.03 | −22 لكل كود B | 0.20 |

**درجة البطارية:** المحرك يعمل (`rpm > 500`): < 12.0 = 35، < 13.2 = 62، > 15.0 = 45، > 14.8 = 78، غير ذلك 100. متوقف: < 11.8 = 30، < 12.2 = 55، < 12.6 = 78.

**شدة الكود:** U والاحتراق الخاطئ و`P0217` و`P0600`–`P0606` مرتفعة؛ C وبقية P متوسطة؛ B منخفضة. لا كود يعطي «حرج» في هذا المحرك.

**الحالة:** ≥ 85 جيد، ≥ 70 متابعة، ≥ 50 تحذير، أقل حرج. وجود ملاحظة مرتفعة يرفعها إلى تحذير على الأقل، ومتوسطة إلى متابعة.

**الثقة:** `0.15 + التغطية×0.45 + min(العينات،50)/50×0.25 + 0.05`، وصفر بلا تغطية. عملياً أقصاها 0.90.

**الملاحظات:**
- *شذوذ:* 8 قراءات على الأقل، `z ≥ 3.5` على الوسيط وMAD×1.4826، وقراءتان من آخر ثلاث ≥ 2.5. لستة حساسات (`HealthSensorKeys.anomalyEligible`).
- *اتجاه:* 6 نقاط ومدى يومين؛ البطارية ≤ −0.02 فولت/يوم وR² ≥ 0.30؛ LTFT ≥ 0.5%/يوم وR² ≥ 0.35.
- *ارتباط:* كودان في النظام نفسه، خلطة مع احتراق خاطئ، `P0128` مع حساس الحرارة، كود U مع جهد < 12.2، `P0420` مع خلطة فقيرة.

**سجل الصحة المحلي:** `recordDtcObservation` يدمج الأكواد: عدد المرات، العودة بعد الغياب `reappearanceCount`، العودة بعد المسح `returnedAfterClear`، والعداد عند أول وآخر ظهور. الكود الغائب عن فحص ناجح يصبح تاريخياً ولا يُحذف. `migrate` ينقل السجل من هوية أدنى إلى هوية أدق.

### تقارير PDF

**الأسماء التقنية:** `DiagnosticReportService.build`، `DiagnosticReportData`، `ReportOptions`، `ReportSection`، `shapeArabic`.
**المشغّل:** مركز التقارير، شاشة الأعطال، شاشة الفحص، شاشة الصحة، شاشة التحليل الذكي، والمساعد. المعاينة والمشاركة عبر حزمة `printing`؛ التطبيق لا يحتفظ بنسخة من الملف.

| النوع `ReportType` | يتطلب فحصاً | المحتوى الافتراضي |
|---|---|---|
| `quick` | نعم | المركبة، الملخص، الحالة، الأكواد، القراءات الحية، التوصيات |
| `comprehensive` | نعم | كل الأقسام + الأنظمة + إطارات التجميد + الشروحات + السجل المحفوظ |
| `dtc` | نعم | الملخص، الأكواد، إطارات التجميد، الشروحات، التوصيات |
| `vehicleHealth` | نعم | الملخص، الأنظمة، القراءات، السجل المحفوظ، التوصيات |
| `maintenance` | لا | جدول الصيانة وسجلها (`maintenanceReportSections`) |
| `baseline` | لا | الجمع المحلي ونتيجة الخادم (`baselineReportSections`) |
| `prePostRepair` | لا | إصلاح محدد قبل/بعد (`prePostRepairSections`) |
| `aiAnalysis` | لا | نتيجة التحليل المتعدد كما أعادها الخادم؛ يستخدمه المساعد أيضاً |
| `multiSession` | لا | مقارنة جلسات مختارة ودورة حياة الأكواد |

- **ثابت في كل تقرير:** ترويسة برقم `DS-<زمن>`، المركبة وVIN والعداد بمصدره، الجهاز والفيرموير، تنبيه ختامي، وترقيم الصفحات. مواصفات المركبة تُضاف للتقارير المعتمدة على فحص.
- **خيارات الخصوصية:** `maskVin` (أول 3 وآخر 4 محارف) و`hideVehicleName`. لا تشمل السجل المحفوظ (المشكلة DATA-2).
- **الشروحات:** `generateReportPdf` ينتظر تحليل الأعطال أو يطلبه. إن نقص شرح يُسأل المستخدم قبل المتابعة بالمتاح. تغيير المركبة أو الفحص أثناء التجهيز يلغي العملية.
- **العربية:** حزمة `pdf` لا تشكّل العربية بشكل صحيح، فيستبدل `shapeArabic` الأحرف بأشكالها السياقية ويرتب السطر بصرياً بخط Amiri. لا يُمرَّر `textDirection: rtl` لأنه يفسد النتيجة. كسر الأسطر يدوي من مقاييس الخط.

<a id="s8"></a>

## 8. توثيق الشاشات

### قواعد عامة وجدول شاشات التشخيص

الإحالة `:N` داخل قسم شاشة تعني السطر N في الملف المذكور في أول القسم («الملف»). عند الإحالة إلى ملف آخر يُكتب المسار كاملاً.

#### قواعد عامة تنطبق على كل الشاشات

| الموضوع | السلوك الفعلي | الموقع |
|---|---|---|
| اللغة | `locale` ثابتة على `ar` مع `supportedLocales` = `ar` و`en`. لا يوجد في التطبيق ما يغيّر اللغة، لذلك النصوص الإنجليزية الموجودة في بعض الملفات لا تظهر في التشغيل العادي، وتظهر في الاختبارات فقط. | `lib/main.dart:64` |
| الاتجاه | `Directionality` مفروض RTL على كامل الشجرة. القيم التقنية (VIN، الأكواد، الأرقام مع وحدات لاتينية) تُعرض LTR موضعياً. | `lib/main.dart:78` |
| الوضع الفاتح والداكن | `themeMode` من `AppController.themeMode`؛ الألوان عبر `Palette.of(context)` و`AppAccentColor.of(context)`. | `lib/main.dart:59`، `lib/theme/app_colors.dart` |
| تقليل الحركة | `AppPolicies` يضبط `MediaQuery.disableAnimations` عند إعداد النظام أو `reduceMotion` أو `vehicleInMotion`. | `lib/main.dart:337` |
| حجم الخط | تكبير النظام محصور بين 1 و1.6 (`AppTypeScale.maxTextScale`). | `lib/main.dart:359` |
| العرض الأقصى | عمود موسّط بعرض 1100 على الشاشات الأعرض. | `lib/main.dart:355` |
| الحالة | `AppScope` من نوع `InheritedNotifier<AppController>`؛ كل ويدجت يقرأ `context.controller` يُعاد بناؤه مع أي `notifyListeners`. | `lib/controllers/app_scope.dart` |
| التنقل | أمري بالكامل (`Navigator.push(MaterialPageRoute)`، `showModalBottomSheet`، `showDialog`). لا توجد مسارات مسمّاة ولا `onGenerateRoute` ولا حزمة توجيه. | مؤكد بالبحث في `lib/` كاملاً |
| انتقال الصفحات | `AppPageTransitions` على Android وWindows وLinux (تلاشٍ وانزلاق 4% في اتجاه القراءة)، و`CupertinoPageTransitionsBuilder` على iOS وmacOS. | `lib/theme/app_theme.dart:118`، `lib/widgets/app_motion.dart:1002` |

#### جدول الشاشات في هذا النطاق

| الاسم العربي / الإنجليزي | الصنف | الموقع | طريقة الفتح | نصوص إنجليزية |
|---|---|---|---|---|
| شاشة البداية / — | `SplashScreen` | `lib/main.dart:261` | `home` لأول 1500 مللي ثانية | لا |
| الهيكل الرئيسي / — | `MainShell` | `lib/screens/main_shell.dart:70` | `home` بعد البداية عبر `_BootShell` | تسميات التبويبات |
| الرئيسية / Home | `HomeScreen` | `lib/screens/home_screen.dart:42` | تبويب 0 | جزئياً |
| الأعطال / Faults | `FaultsScreen` | `lib/screens/faults_screen.dart:45` | الأدوات ← الأعطال | بطاقة العطل فقط |
| الأدوات / Tools | `AllToolsScreen` | `lib/screens/all_tools_screen.dart:11` | تبويب 1 | نعم |
| البيانات الحية / Live Data | `LiveDataScreen` | `lib/screens/live_data_screen.dart:36` | push | لا |
| الفحص الشامل / Comprehensive Scan | `DiagnosticScannerScreen` | `lib/screens/diagnostic_scanner_screen.dart:32` | push | بطاقة العطل فقط |
| تفاصيل العطل (العنوان هو الكود) / — | `FaultDetailsScreen` | `lib/screens/fault_details_screen.dart:30` | push | بطاقة الخلاصة فقط |
| سجل تشخيص المركبة / — | `VehicleDiagnosticHistoryScreen` | `lib/screens/vehicle_diagnostic_history_screen.dart:24` | push | لا |
| تفاصيل التقرير التشخيصي / — | `DiagnosticRecordDetailsScreen` | `lib/screens/vehicle_diagnostic_history_screen.dart:249` | push | قسم «التحليل الذكي» فقط |
| أنظمة المركبة / Vehicle Systems | `VehicleSystemsScreen` | `lib/screens/vehicle_systems_screen.dart:16` | push | لا (ورقة المعلومات نعم) |
| إدارة الجهاز / Device Management | `DeviceManagementScreen` | `lib/screens/device_management_screen.dart:20` | push | لا |
| التنبيهات / Notifications | `NotificationsScreen` | `lib/screens/notifications_screen.dart:85` | push | لا |
| المراقبة والتنبيهات / — | `MonitoringSettingsScreen` | `lib/screens/monitoring_settings_screen.dart:21` | push | لا |
| قص صورة المركبة / — | `VehicleImageCropScreen` | `lib/screens/vehicle_image_editor.dart:178` | push بوضع `fullscreenDialog` ويعيد `ProcessedVehicleImage` | لا |

### خريطة التنقل في التطبيق كاملاً

المستطيلات شاشات، والأشكال البيضوية أوراق سفلية، والأسهم المتقطعة تبديل تبويب (`MainShellState.selectTab`) لا دفع شاشة. الشاشات خارج نطاق هذا الجزء تظهر كعُقد فقط.

```mermaid
flowchart TD
  SPLASH["SplashScreen"] -->|"1500ms"| SHELL["MainShell عبر _BootShell"]
  SHELL --> HOME["0 الرئيسية HomeScreen"]
  SHELL --> FAULTS["1 الأعطال FaultsScreen"]
  SHELL --> TOOLS["2 الأدوات AllToolsScreen"]
  SHELL --> HEALTH["3 الصحة HealthScreen"]
  SHELL --> ASSIST["4 المساعد VehicleAssistantScreen"]
  SHELL --> SETTINGS["5 الإعدادات SettingsScreen"]

  HOME -->|"الشارة، إدارة الأجهزة"| DEVICE["DeviceManagementScreen"]
  HOME -->|"زر السجل"| HISTORY["HistoryScreen"]
  HOME -->|"الجرس"| NOTIF["NotificationsScreen"]
  HOME --> VSEL(["ورقة اختيار أو إضافة مركبة"])
  HOME --> VSPEC(["ورقة مواصفات المركبة"])
  HOME --> VIMG(["ورقة صورة المركبة"])
  VIMG --> CROP["VehicleImageCropScreen"]
  HOME -->|"سجل الصحة"| HREC["VehicleHealthRecordScreen"]
  HOME -->|"سجل التشخيص"| DHIST["VehicleDiagnosticHistoryScreen"]
  HOME -->|"المقاييس المفضلة"| LIVE["LiveDataScreen"]
  HOME -->|"العداد والصيانة"| MAINT["MaintenanceCenterScreen"]
  HOME -->|"شريط اسأل عن سيارتك"| CONV["AssistantConversationScreen"]
  HOME -->|"المراقبة"| MON["MonitoringSettingsScreen"]
  HOME -->|"أداة مميزة"| SCAN["DiagnosticScannerScreen"]
  HOME -->|"أداة مميزة"| TRIPS["TripsScreen"]
  HOME -.->|"عرض المزيد"| TOOLS
  HOME -.->|"الأعطال"| FAULTS
  HOME -.->|"حلقة الصحة"| HEALTH
  HOME -.->|"الشريط بلا مركبة"| ASSIST

  TOOLS --> SCAN
  TOOLS --> LIVE
  TOOLS --> ASSIST2["VehicleAssistantScreen كصفحة"]
  TOOLS --> MAINT
  TOOLS --> REPORTS["ReportsCenterScreen"]
  TOOLS --> DEVICE
  TOOLS --> SYSTEMS["VehicleSystemsScreen"]
  TOOLS --> TRIPS
  TOOLS --> BASE["BaselineScreen"]
  TOOLS --> NOTIF
  TOOLS --> AIA["AiAnalysisScreen"]
  TOOLS --> SYNC["SyncStatusScreen"]

  FAULTS --> FDET["FaultDetailsScreen"]
  FAULTS --> CONV
  SCAN --> FDET
  SCAN --> SYSTEMS
  SCAN --> DEVICE
  SCAN --> CONV
  SYSTEMS --> SCAN
  FDET --> CONV
  AIA --> FDET
  AIA --> CONV

  LIVE --> LSHEET(["ورقة تفاصيل الحساس"])
  LIVE --> MON
  LIVE --> CONV
  LSHEET --> NOTIF
  LSHEET --> CONV

  HREC --> DHIST
  DHIST --> DREC["DiagnosticRecordDetailsScreen"]
  DHIST --> AIA
  DHIST --> CONV
  DREC --> CONV

  NOTIF --> NPREF(["ورقة تفضيلات التنبيهات"])
  NPREF --> MON
  MON --> NPREF
  NOTIF --> MON
  NOTIF --> CONV
  NOTIF -->|"fault"| FDET
  NOTIF -->|"maintenance"| MAINT
  NOTIF -->|"baseline"| BASE
  NOTIF -->|"device"| DEVICE
  NOTIF -->|"session"| SCAN
  NOTIF -->|"sensor"| LIVE
  NOTIF -.->|"healthScore: يعود للهيكل ولا يبدّل التبويب، المشكلة UIA-25"| SHELL

  SETTINGS --> MON
  HEALTH --> CONV
  MAINT --> CONV
  BASE --> CONV
  TRIPS --> TSHEET(["ورقة تفاصيل الرحلة"])
  TSHEET --> ROUTE["TripRouteScreen"]
  TSHEET --> CONV
  REPORTS --> AIA
  REPORTS --> PDFP["ReportPreviewPage"]
  REPORTS --> CONV
  ASSIST --> CONV
  ASSIST2 --> CONV
  CONV -->|"إجراءات ومصادر الرد عبر runAssistantAction وopenAssistantSource"| ACT["FaultDetails، DiagnosticRecordDetails، AiAnalysis، LiveData، Reports، Trips، Scanner، Notifications، Maintenance، Baseline"]

  SHELL -->|"إشعار النظام أو شريط التنبيه أو اللافتة الحرجة"| NOTIF
```

نقاط الدخول من خارج الشاشات كلها في `_BootShellState` (`lib/main.dart:100`): `_openNotification` يفتح `openNotificationLink` إن كان للتنبيه رابط وإلا شاشة التنبيهات. `_showInAppAlert` يعرض `SnackBar` لمدة 6 ثوانٍ بزر «عرض». `_syncCriticalBanner` يعرض `MaterialBanner` ثابتة بزرَّي «عرض التفاصيل» و«تم الاطلاع» ما دام هناك تنبيه حرج نشط. أثناء حركة المركبة لا يظهر إلا ما خطورته `high` فأعلى.

### الهيكل الرئيسي `MainShell`

الملف: `lib/screens/main_shell.dart`

| البند | التفاصيل |
|---|---|
| الغرض | خمسة تبويبات في `IndexedStack` تحفظ حالتها. |
| الترتيب | `kHomeTabIndex` = 0، `kToolsTabIndex` = 1، `kDriveTabIndex` = 2 «وضع القيادة»، `kAssistantTabIndex` = 3، والإعدادات 4. «الأعطال» و«الصحة» داخل الأدوات، وعدد الأعطال على أيقونة الأدوات. |
| التخطيط | أقل من 840: `NavigationBar` سفلي. 840 فأكثر (`AppBreakpoints.expanded`): `NavigationRail` على جهة البداية. إذا قلّ نصيب التبويب عن 64 تظهر تسمية المختار فقط. |
| البناء المؤجل | تبويب المساعد يُبنى عند أول زيارة فقط (`_assistantVisited` `:90`)، فلا طلبات للخادم عند الإقلاع. |
| الرجوع | `PopScope`: من أي تبويب غير الرئيسية يعود إلى الرئيسية بدل الخروج (`:219`). |
| إعادة الضغط | الضغط على التبويب الحالي يستدعي `_scrollToTop` `:124` ويعيد قائمته إلى الأعلى. |
| الشارة | عدد `controller.dtcCodes` فوق أيقونة الأعطال مع وصف لقارئ الشاشة (`:171`). |
| الحركة | تلاشٍ وانزلاق 2.5% خلال 300 مللي ثانية، ونبضة للأيقونة المختارة. كلاهما يتوقف مع تقليل الحركة. التبويبات المخفية عليها `TickerMode` مُعطّل. |
| دوال الفتح | `openToolsTab` و`openAssistantTab` تبدّلان التبويب وتعملان حين يكون `MainShell` سلفاً للسياق. `openFaults` و`openHealth` تفتحان شاشة من أي مكان. |
| المفاتيح | `nav-icon-pop-<index>` |

`SplashScreen` (`lib/main.dart:261`) ثابتة: أيقونة سيارة واسم التطبيق ووصف عربي، مع تكبير من 0.85 إلى 1 خلال 700 مللي ثانية. خلفيتها داكنة في الوضعين.

### الرئيسية `HomeScreen`

الملف: `lib/screens/home_screen.dart`

**الغرض:** الاتصال بالجهاز، وعرض المركبة النشطة، وملخص حالتها، ومدخل إلى الأدوات والمساعد.

**الأقسام بترتيب ظهورها**

| # | القسم | الويدجت | الموقع |
|---|---|---|---|
| 1 | شريط التطبيق: العنوان «DriveScope»، شارة الاتصال، السجل، الجرس | `_HomeStatusIndicator`، `HeaderHistoryButton`، `HomeNotificationBell` | `:265` |
| 2 | بطاقة الترحيب، تظهر فقط عند عدم الاتصال | `_DashboardHero` داخل `WelcomeCollapseSlot` | `:1395`، `lib/screens/home_widgets/home_connection.dart:181` |
| 3 | «المركبة المختارة غير مدعومة للفحص»، عند `vehicleUnsupported` | `DiagNotice` | `:311` |
| 4 | بطاقة العودة بعد غياب 48 ساعة | `SmartWelcomeBackCard` | `lib/screens/home_widgets/smart_welcome_back_card.dart:54` |
| 5 | بطاقة المركبة | `HomeVehicleCard` | `lib/screens/home_widgets/vehicle_card.dart:29` |
| 6 | دوّار نظرة المركبة (3 صفحات) | `VehicleOverviewCarousel` | `lib/screens/home_widgets/vehicle_overview_carousel.dart:111` |
| 7 | الأدوات المميزة | `HomeQuickToolsSection` | `lib/screens/home_widgets/home_quick_tools.dart:32` |
| ثابت | شريط «اسأل عن سيارتك...» أسفل الشاشة | `QuickAIConversationBar` | `lib/screens/home_widgets/quick_ai_bar.dart:88` |

**العناصر التفاعلية في الشاشة نفسها**

| العنصر | ما يستدعيه | ملاحظات |
|---|---|---|
| السحب للتحديث | `controller.scan` `:286` | يبدأ **بحث Bluetooth** لا تحديث بيانات. انظر المشكلة UIA-1. |
| «الاتصال بالجهاز» / «إعادة المحاولة» | `_connect` `:214` | بلا جهاز سابق يفتح `DeviceManagementScreen`، وإلا `controller.reconnectLastDevice()`. معطّل أثناء الاتصال. المفتاح `home-connect-button`. |
| «إدارة الأجهزة» | `_openDeviceManagement` `:207` | push |
| شارة الاتصال | `DeviceManagementScreen` `:1367` | مساحة لمس 48 |
| «مسح الاختيار» | `controller.clearVehicle` `:319` | تظهر فقط عند سنة صنع قبل `AppController.minObdYear` |
| تبديل المركبة | `_openVehicleSelection` `:246` | يفتح `_VehicleSelectionSheet` |

**مراحل الاتصال:** `HomeConnectionPhase` (غير متصل، جارٍ، متصل، فشل) تُشتق في `homeConnectionPhase` (`lib/screens/home_widgets/home_connection.dart:20`) من حالة الخدمة الفعلية ومن نتيجة محاولة البطاقة. `HomeConnectionBadge` (`lib/screens/home_widgets/home_connection.dart:113`) تعرض «الجهاز متصل» بلون التحذير حين تكون `vehicleLink` = `noResponse` أو `standby`، و«متصل» في غير ذلك.

**الحركة:** عند الاتصال الفعلي تطير بطاقة الترحيب إلى الشارة خلال 350 مللي ثانية (`kWelcomeCollapseDuration`) عبر `WelcomeFlightLayer` في الـ `Overlay`، وترتد الشارة قليلاً (`BadgeReceivePulse`). مع تقليل الحركة: تلاشٍ 160 مللي ثانية بلا طيران. إن كانت الرئيسية غير معروضة تُطبَّق الحالة النهائية مباشرة (`:125`).

**مصادر البيانات:** `status`، `connected`، `busy`، `lastDeviceId`، `vehicleLink`، `vehicleUnsupported`، `vehicleYear`.

#### ورقة اختيار المركبة `_VehicleSelectionSheet` (`:354`)

تُفتح من زر التبديل أو من الحالة الفارغة. البحث عبر `vehicleDetailsRepository.search` بتأخير 350 مللي ثانية ورقم جيل يلغي النتائج القديمة.

| الحالة | العرض |
|---|---|
| حقل فارغ | «أدخل اسماً أو رقم هيكل للبحث عن المركبات.» ولا تُعرض قائمة بالمركبات المسجّلة |
| تحميل | `CircularProgressIndicator` |
| خطأ | نص الاستثناء كما هو (`_error = '$error'` عند `:410`) بلا زر إعادة محاولة |
| بلا نتائج | «لا توجد مركبات مطابقة.» |
| نتائج | `ListTile` لكل مركبة؛ الضغط يستدعي `controller.selectVehicle(vehicle)` ويغلق الورقة |

«إضافة مركبة جديدة» يبدّل الورقة إلى `_VehicleRegistrationForm` (`:518`). زرّا الرجوع والإغلاق معطّلان أثناء الحفظ، لكن سحب الورقة للأسفل أو الضغط خارجها يبقى متاحاً ويُفقد الإدخال بلا تأكيد.

#### نموذج إضافة مركبة (9 خطوات)

| الخطوة | المحتوى | الإجراءات |
|---|---|---|
| 1–7 | `VehicleSpecForm` (قسمه أدناه) | — |
| 8 | VIN، الاسم، عداد المسافة الاختياري | `_readVinFromDevice` `:664` ← `controller.readVinForRegistration`؛ `_readOdometerFromVehicle` `:688` ← `controller.readOdometerFromVehicle` |
| 9 | `_RegistrationSummary` `:1210` ثم «حفظ المركبة» | `_save` `:709` ← `controller.saveVehicleDetails(selectAfterSave: false)` ثم `recordVehicleOdometer` |

- VIN: 17 محرفاً، بلا I وO وQ. عند اكتماله يُفك ترميزه محلياً، ولأرقام أمريكا الشمالية يُرسل **تلقائياً** إلى خدمة NHTSA العامة (`:626`)، ولغيرها بزر «بحث مفصّل عبر NHTSA». النتيجة في `_VinDecodeCard` `:1037`.
- العداد: 0 إلى 2,000,000 كم (`_maxOdometerKm` `:552`)، ويقبل الأرقام العربية عبر `parseLocalizedNumber`. مصدره `ecu` بعد القراءة ويصبح `manual` عند أي تعديل.
- بعد الحفظ لا تُختار المركبة تلقائياً: يعود المستخدم إلى البحث ورقم الهيكل معبّأ، وعليه الضغط على النتيجة.
- أخطاء القراءة تمر عبر `vehicleReadFailureMessage` (`lib/screens/diagnostic_common.dart:494`) التي تشرح السبب والبديل اليدوي.
- المفاتيح: `registration`، `registration-vin-shortcut`، `registration-odometer`، `registration-read-odometer`، `vin-decode:<vin>`، `vin-decode-apply`، `vin-decode-online`.

#### بطاقة المركبة `HomeVehicleCard`

الملف: `lib/screens/home_widgets/vehicle_card.dart`

| الجزء | الويدجت | الإجراء |
|---|---|---|
| الحالة الفارغة (مفتاح `no-vehicle`) | `_EmptyVehicle` `:116` | «اختيار أو إضافة مركبة» ← `onSelectVehicle` |
| الصورة البطل | `VehicleHeroImage` `:289` داخل `VehicleHeroImageContainer` `:344` | `hero-switch-vehicle` ← ورقة الاختيار؛ `hero-edit-image` ← `showVehicleImageOptions` |
| «عرض المزيد» (مفتاح `vehicle-card-more`) | `MotionExpandable` | مطوي افتراضياً، ويضم السنة وVIN والمواصفات والاختصارات. يبقى تحذير عدم مطابقة VIN ظاهراً عليه |
| السنة | `_SpecTile` `:623` | عرض فقط |
| العداد | `_OdometerTile` `:719` | `openMaintenanceCenter`. يُقرأ فقط إن كان مركز الصيانة محمّلاً للمركبة نفسها، وإلا «—» |
| VIN | `_VinTile` `:838` و`_CopyVinButton` `:904` | نسخ إلى الحافظة وتأكيد 1600 مللي ثانية؛ شارة «مقروء من الجهاز» أو «لا يطابق السيارة المتصلة» |
| المواصفات (مفتاح `vehicle-specs-tile`) | `_SpecTile` و`_SpecLine` `:398` | `showVehicleSpecsEditor` |
| اختصارات | `_RecordButton` `:953` | `VehicleHealthRecordScreen`، `VehicleDiagnosticHistoryScreen` |

ارتفاع الصورة بنسبة 3:2 من العرض، بحد أدنى 200 وأقصى 40% من ارتفاع الشاشة أو 380. التدرّج والنص الأبيض فوق الصورة ثابتان في الوضعين. التبديل بين المركبات بتلاشٍ عبر `MotionSwitcher` والمفتاح `vehicle:<id>`. الملف يحمل نصوصاً عربية وإنجليزية، ما عدا التلميح `selectVehicle` المتروك بالعربية عمداً (`:71`).

#### دوّار نظرة المركبة `VehicleOverviewCarousel`

الملف: `lib/screens/home_widgets/vehicle_overview_carousel.dart`

| الصفحة | الويدجت والمفتاح | المحتوى والحالات | الإجراءات |
|---|---|---|---|
| 1 المقاييس المفضلة | `FavoriteLiveGaugesPage` `:405`، مفتاح `carousel-page-favorites` | حتى 6 مقاييس `FavoriteSensorGaugeCard`. الترويسة: «تحديث مباشر» أو «بانتظار القراءات» أو «لا جمع حي الآن». الفارغة: `FavoriteGaugesEmptyState` `:507` | `OpenLiveDataButton` `:553`؛ المقياس يفتح `LiveDataScreen`؛ النجمة تستدعي `toggleFavoriteLive` |
| 2 حالة المركبة | `VehicleHealthStatusPage` `:613` ← `VehicleOverviewCard` | حلقة درجة الصحة وأربعة أسطر؛ «لم تُقرأ بعد» و«لا خطة بعد» و«غير كافٍ» حين تغيب البيانات | الحلقة ← تبويب الصحة؛ الأعطال ← تبويب الأعطال؛ الصيانة والتنبيهات والمراقبة ← push |
| 3 الصيانة | `MaintenanceOverviewPage` `:626`، مفتاح `carousel-page-maintenance` | بلا مركبة، هيكل تحميل (`SkeletonList`)، بلا خطة، ملخص بثلاثة عدادات وحتى 3 بنود أولوية. البنود بلا بيانات كافية تُذكر منفصلة ولا تُعدّ سليمة | كل الخلايا و`ViewMoreMaintenanceButton` `:972` ← `openMaintenanceCenter` |

`VehicleOverviewPageIndicator` `:342`: شريط تبديل فوق البطاقات بثلاثة أقسام مسمّاة بارتفاع 48، تتبع كبسولته السحب، مفاتيحها `carousel-indicator-0..2`. ارتفاع الدوّار يتبع ارتفاع الصفحة المقيسة. مؤقّت كل 5 ثوانٍ يحدّث نص «منذ» فقط ولا يرسل أوامر OBD. لا تدوير تلقائي.

`VehicleOverviewCard` (`lib/screens/home_widgets/vehicle_overview.dart:35`): عتبات اللون 80 فأكثر سليم، و60 إلى أقل من 80 تحذير، وما دونها حرج. كل نصوصها عربية بلا بديل إنجليزي.

#### بطاقة العودة `SmartWelcomeBackCard`

الملف: `lib/screens/home_widgets/smart_welcome_back_card.dart`

تظهر حين توجد `userActivity.pendingReturn` ويسمح `controller.canShowWelcomeBack` (تتنحى أثناء التنبيه الحرج والقيادة والفحص). النص من `WelcomeBackMessageService.compose` ويبقى ثابتاً طوال ظهورها.

| العنصر | المفتاح | الإجراء |
|---|---|---|
| `UpdateOdometerButton` `:326` | `welcome-back-odometer` | `openMaintenanceCenter(updateOdometer: true)` ثم إغلاق البطاقة |
| `UpdateVehicleDetailsButton` `:366` | `welcome-back-vehicle` | `showVehicleSpecsEditor` ثم إغلاق البطاقة |
| `DismissWelcomeBackButton` `:391` | `welcome-back-later` | `_dismiss` ← `dismissReturn` |

مفتاح البطاقة `smart-welcome-back-card`. الحركة: فتح 260 وإغلاق 200 مللي ثانية. عربي وإنجليزي.

#### الأدوات المميزة وشريط المساعد

- `HomeQuickToolsSection`: ثلاث بطاقات `QuickToolCard` (`lib/screens/home_widgets/home_quick_tools.dart:101`) بمفاتيح `quick-tool:comprehensive_scan` و`quick-tool:maintenance_center` و`quick-tool:trips`، ثم `ViewAllToolsButton` (`lib/screens/home_widgets/home_quick_tools.dart:183`، مفتاح `view-all-tools-button`) الذي يبدّل إلى تبويب الأدوات.
- `QuickAIConversationBar` (مفتاح `quick-ai-conversation-bar`) ليس حقل كتابة؛ الضغط عليه أو على السهم (`quick-ai-conversation-button`) يستدعي `openQuickAIConversation` (`lib/screens/home_widgets/quick_ai_bar.dart:40`): مع مركبة يجهّز محادثة جديدة ويدفع `AssistantConversationScreen(autofocus: true)` بانتقال من الأسفل، وبلا مركبة يبدّل إلى تبويب المساعد.
- `HeaderHistoryButton` (`lib/screens/home_widgets/quick_ai_bar.dart:242`، مفتاح `header-history-button`) ← `HistoryScreen`.

#### ورقة مواصفات المركبة

الملف: `lib/screens/home_widgets/vehicle_specs_editor.dart`

`showVehicleSpecsEditor` `:16` تفتح `_VehicleSpecsEditorSheet` `:29` للمركبة النشطة، وبلا مركبة لا تفعل شيئاً. تعرض `VehicleSpecForm(identityLocked: true)` وزر الحفظ (مفتاح `vehicle-specs-save`) ← `controller.updateVehicleSpecs`. رسالة النتيجة تفرّق بين الحفظ الدائم و«حُفظت لهذه الجلسة فقط». عربي وإنجليزي.

### شاشة الأدوات `AllToolsScreen`

الملف: `lib/screens/all_tools_screen.dart`

عنوان وسطر وصف ثم `ToolsHub` (`lib/screens/home_widgets/vehicle_overview.dart:434`)، وهي شبكة `AdaptiveTileGrid` بحد أدنى 104 للبلاطة وحتى 6 أعمدة. المصدر الوحيد لقائمة الأدوات هو `appTools()` (`lib/screens/home_widgets/vehicle_overview.dart:308`)، ومفتاح كل أداة `tool-grid-item:<id>`.

| المعرّف | العربية | الإنجليزية | الشاشة |
|---|---|---|---|
| `comprehensive_scan` | الفحص الشامل | Comprehensive Scan | `DiagnosticScannerScreen` |
| `live_data` | البيانات الحية | Live Data | `LiveDataScreen` |
| `ai_assistant` | اسأل AI | Ask AI | `VehicleAssistantScreen(source: 'vehicle_dashboard')` |
| `maintenance_center` | مركز الصيانة | Maintenance Center | `_MaintenanceRoute` ← `MaintenanceCenterScreen` |
| `reports` | مركز التقارير | Reports | `ReportsCenterScreen` |
| `device_management` | إدارة الجهاز | Device Management | `DeviceManagementScreen` |
| `vehicle_systems` | أنظمة المركبة | Vehicle Systems | `VehicleSystemsScreen` |
| `trips` | الرحلات | Trips | `TripsScreen` |
| `baseline` | خط الأساس | Baseline | `BaselineScreen` |
| `notifications` | التنبيهات (مع شارة غير المقروء) | Notifications | `NotificationsScreen` |
| `ai_analysis` | التحليل الذكي للجلسات | AI Session Analysis | `AiAnalysisScreen` |
| `sync` | المزامنة مع الخادم | Server Sync | `SyncStatusScreen` |

لا توجد حالات تحميل أو خطأ لأن المحتوى ثابت، ولا تُعطَّل أي أداة عند عدم الاتصال؛ كل شاشة تشرح حالتها بنفسها. الشاشة عربية وإنجليزية، وتدخل الشبكة بحركة `MotionEntrance`.

### البيانات الحية `LiveDataScreen`

الملف: `lib/screens/live_data_screen.dart`

**الغرض:** عرض كل ما قرأه المتحكم فعلاً. الشاشة لا ترسل أوامر OBD؛ الجمع مركزي في المتحكم.

| # | القسم | الويدجت | شرط الظهور |
|---|---|---|---|
| 1 | شريط التطبيق: سؤال المساعد، مفتاح الجمع التلقائي، معلومات الصفحة | `AskAssistantButton`، `Switch`، `PageInformationButton` | دائماً |
| 2 | شريحة التواصل وزر التسجيل | `_CommunicationChip` `:729`، `_RecordButton` `:788` | دائماً |
| 3 | حالة المراقبة | `MonitoringStatusStrip` | دائماً |
| 4 | بطاقة الحالة | `_StateCard` `:844` | حين لا جمع أو لا قيم |
| 5 | ملاحظات: ECU لا ترد، خطأ الجمع، حدود الفيرموير | `_NoteCard` `:882`، `ErrorBanner` | حسب الحالة |
| 6 | ملخص العدّ وآخر تحديث | `_StatusStrip` `:927` | توجد قيم |
| 7 | المفضلة | `_FavoritesSection` `:1060` | توجد قيم |
| 8 | كل القراءات مع شرائح الفئات | `_SensorsSection` `:1461`، `_SensorTile` `:1547` | توجد قيم |
| 9 | PIDs مدعومة لم تُقرأ | `_SupportedPidsSection` `:2122` | متصل وفيرموير v2 |
| 10 | التسجيلات | `_RecordingsSection` `:2244` | دائماً |

**العناصر التفاعلية**

| العنصر | ما يستدعيه |
|---|---|
| مفتاح الجمع التلقائي | `controller.setAutoLiveCollection` (متاح عند الاتصال فقط) |
| «تشغيل الجمع التلقائي» | الدالة نفسها بقيمة `true`، وتظهر بعد إيقاف المستخدم للجمع |
| «تسجيل» / زر الإيقاف | `controller.startLiveRecording`، و`_stopRecording` `:116` ← `stopLiveRecording` مع رسالة بعدد العينات |
| النجمة | `_toggleFavorite` `:416` ← `controller.toggleFavoriteLive`؛ الحد 6 (`maxFavorites` `:43`) مع رسالة عند الامتلاء |
| بطاقة حساس أو مقياس | `_openDetails` `:434` ← ورقة `_LiveValueSheet` `:1688` |
| شرائح الفئات | تصفية محلية |
| شريط المراقبة | `MonitoringSettingsScreen` |
| «عرض التنبيه» داخل حلقة الشذوذ | `NotificationsScreen` |

**ورقة تفاصيل الحساس:** القيمة والشارات، حلقات الشذوذ المفتوحة وحتى 3 سابقة (`_SensorAnomalySection` `:2516`)، `LiveLineChart` التفاعلي، إحصاءات الجلسة، PID والمصدر والمجال الفيزيائي، النطاقات المرجعية مع مصدر كل منها (`_ReferenceRangesCard` `:2721`)، ومقارنة تاريخية تحتاج 5 قراءات محفوظة على الأقل (`minHistorySamples` `:46`).

**الحالات**

| الحالة | العرض |
|---|---|
| غير متصل، لا مركبة، VIN غير مطابق، مركبة غير مدعومة | `_StateCard` بالسبب، بلا زر انتقال إلى إدارة الجهاز أو اختيار المركبة |
| بانتظار أول القيم | «بانتظار أول القيم» مع `MotionSkeleton` أثناء الجلب |
| قديمة | بعد 12 ثانية بلا تحديث (`AppController.liveStaleAfter`): إطار تحذير وشارة «قديمة» |
| آخر قراءة | من جلسة سابقة أو بعد توقف الجمع، في بطاقات المفضلة بالرئيسية |
| غير متاحة | `_MissingGaugeTile` `:1279` مع السبب: فيرموير v1، غير مدعوم، لا جمع حي، لم يُقرأ بعد |
| خارج المجال الفيزيائي | شارة خطأ وقوس أحمر؛ تعني رداً غير منطقي لا عطلاً |

مؤقّت كل ثانية يعيد بناء الشاشة أثناء الجمع أو التسجيل أو وجود قيم. كل النصوص عربية فقط. المفتاح الوحيد المعلن في الشاشة هو `page-info:liveData` (من `PageInformationButton`).

#### المقياس والمخطط

الملف: `lib/widgets/live_gauge.dart`

- `LiveGauge` `:14`: قوس 270° على المجال الفيزيائي للـ PID، مع علامتي أدنى وأعلى الجلسة. الرقم يظهر فوراً والقوس ينزلق خلال 320 مللي ثانية. اللون محايد ولا يوحي بمجال «طبيعي». لا يُعكس في RTL عمداً.
- `LiveGaugePainter` `:171`، و`LiveLineChart` `:289` مع `LiveLineChartPainter` `:384`: محور زمني فعلي، وخط متوسط متقطع، وتلميح لأقرب قراءة حقيقية عند اللمس أو السحب. أقل من نقطتين يعرض «قراءتان على الأقل لرسم المخطط».

### الأعطال `FaultsScreen`

الملف: `lib/screens/faults_screen.dart`

**الغرض:** أكواد آخر قراءة فعلية مع تحليلها، للعرض فقط. إطار التجميد ومسح الأكواد وتصدير PDF في «الفحص الشامل» (قرار المالك، 2026-12-17).

| الحالة | العرض |
|---|---|
| `controller.busy` | استبدال الجسم كله بـ `SkeletonList` ونص «جارٍ قراءة الأكواد من الجهاز...» (`:94`) مهما كانت العملية الجارية |
| لم تُقرأ أكواد (`hasReadDtc` = false) | `EmptyState` بزر «فحص أكواد الأعطال الآن» ثم الأقسام الثلاثة |
| لا أكواد | «لا توجد أعطال مسجلة» مع وقت آخر فحص وتنبيه أن ذلك ليس ضماناً دائماً |
| توجد أكواد | القائمة أدناه |
| خطأ | `ErrorBanner` أعلى الشاشة، يُغلق بـ `clearError` |
| غير متصل مع نتيجة محفوظة | `DiagNotice` «نتيجة آخر قراءة محفوظة» مع الوقت |

**ترتيب القائمة:** ملخص الخدمة (`_AnalysisHeader` `:332`)، شريط التحميل أو بطاقة الخطأ، `RelatedFaultsSummary`، بطاقة `DiagnosticFaultCard` لكل ملاحظة (كود + وحدة تحكم) بمفتاح `fault-<id>` والأشد خطورة أولاً، `AskAssistantButton`، ثم إطار التجميد والمسح والتصدير.

| العنصر | ما يستدعيه | شرط التفعيل |
|---|---|---|
| زر التحديث، السحب، زر الفحص | `controller.readDtc()` | متصل، مركبة مختارة، غير مشغول (السحب بلا هذه الشروط) |
| بطاقة عطل | `FaultDetailsScreen(code, ecuId)` | — |
| إعادة محاولة التحليل | `controller.analyzeDtcCodes(codes)` | — |

مصادر البيانات: `dtcCodes`، `faultObservations`، `dtcAnalysis`، `dtcAnalysisLoading`، `dtcAnalysisError`، `freezeFrames`، `lastDtcScanTime`، `reportGenerating`. التحليل من `POST /api/analyze/dtc` عبر المتحكم. `DtcSystem` `:22` يصنّف الكود من حرفه الأول ويُستخدم في ترويسة التفاصيل.

#### بطاقة العطل `DiagnosticFaultCard`

الملف: `lib/widgets/diagnostic_fault_card.dart`

مستخدمة في الأعطال والفحص الشامل وتفاصيل العطل وسجل الجلسات. العرض بالترتيب: `FaultCodeHeader` `:265`، شارة الخطورة `FaultSeverityBadge` `:305` (أيقونة ونص ولون)، شارات الحالة `FaultStatusBadge` `:329` بلون محايد، الوصف `FaultBriefDescription` `:357`، ملاحظة السلامة، `FaultLikelyCauses` `:375`، `SuspectedComponentSection` `:388`، `FaultRecommendedAction` `:406`، `FaultRepairRecommendation` `:436`، سطر مصدر المعلومات، ثم `FaultDetailsExpandButton` `:553` لكل حقول الخادم. النصوص في `FaultStrings` `:16` عربية وإنجليزية. سطر المصدر يميّز: جارٍ التحليل، غير متاح، إرشاد مبدئي محلي، كود غير صالح.

### تفاصيل العطل `FaultDetailsScreen`

الملف: `lib/screens/fault_details_screen.dart`

تُفتح من بطاقات الأعطال ومن التنبيهات ومن المساعد ومن `AiAnalysisScreen`. مساران:

1. **كود من آخر فحص:** يعرض نتيجة `controller.dtcAnalysis` بلا طلب جديد.
2. **كود غير موجود في آخر فحص:** يرسل طلباً تلقائياً عند الفتح (`_load` `:94` ← `dtcAnalysisService.analyzeCodes`) وحالاته loading وloaded وnotFound وerror. لا توجد في الواجهة خانة إدخال يدوي للكود؛ عبارة «كود مُدخل يدوياً» تظهر لكل كود خارج آخر فحص.

| القسم | الويدجت |
|---|---|
| ترويسة الكود وزر النسخ وشرائح النظام والخطورة | `_HeaderCard` `:316` |
| الخلاصة | `DiagnosticFaultCard(showHeader: false)` |
| سؤال المساعد مع إطار التجميد المرتبط | `AskAssistantButton` `:182` |
| الشرح والخطورة ثم الأسباب والأعراض وخطوات التشخيص والحلول، كلها مطوية | `_DtcFaultCards` `:464`، `_ApiListCard` `:799` |
| التفاصيل التقنية | `_TechnicalCard` `:622` |
| إخلاء المسؤولية الثابت | `DiagNotice` `:228` |

زر التحديث يستدعي `_retryAnalysis` `:126` (إعادة تحليل كل الأكواد) للكود المكتشف، و`_load` لغيره. حالات العرض: `_LoadingCard` `:880`، `_MissingAnalysisCard` `:920`، `_NotFoundCard` `:945`، `_ErrorCard` `:971` مع إعادة محاولة وتفاصيل تقنية مطوية. `_ApiListCard` يعرض اسم الحقل البرمجي (مثل `possibleCauses`) سطراً فرعياً للمستخدم.

### الفحص الشامل `DiagnosticScannerScreen`

الملف: `lib/screens/diagnostic_scanner_screen.dart`

**الغرض:** فحص قراءة فقط لكل الأوضاع المتاحة، ثم الإجراءات عليه. المصدر `controller.lastScanResult` (في الذاكرة فقط؛ يُفقد عند إغلاق التطبيق، والجلسة نفسها تُحفظ في السجل).

| # | القسم | الويدجت |
|---|---|---|
| 1 | المركبة وحالة Bluetooth والمركبة والفيرموير | `_ScannerHeaderCard` `:294` |
| 2 | تنبيهات: فيرموير قديم، VIN غير مطابق، غير متصل، لا مركبة | `LegacyFirmwareNotice`، `_DisconnectedCard` `:372`، `_NoVehicleCard` `:406` |
| 3 | التحكم بالفحص والتقدّم | `_ScanControlCard` `:429` |
| 4 | ترويسة النتيجة والاكتمال | `_ResultHeaderCard` `:588` |
| 5 | ستة مؤشرات عدّ | `_SummaryMetrics` `:716` |
| 6 | MIL والجاهزية | `_MilReadinessCard` `:834` |
| 7 | حالة الأنظمة | `VehicleSystemsList` |
| 8 | الأعطال حسب النظام | `_FaultsBySystemCard` `:964` |
| 9 | إطارات التجميد | `_FreezeFramesCard` `:1165` |
| 10 | نتائج Mode 06 | `_Mode06Card` `:1297` |
| 11 | وحدات التحكم | `_EcusCard` `:1410` |
| 12 | العداد والمسافات | `_DistancesCard` `:1502` |
| 13 | سجل الخطوات والرد الخام | `_StepsLogCard` `:1577`، `_StepTile` `:1606` |
| 14 | الإجراءات | `_AnalysisActionCard` `:1730`، `_SaveSessionCard` `:1826`، `_ReportCard` `:1924`، `_ClearCodesCard` `:2019` |

| العنصر | ما يستدعيه |
|---|---|
| «بدء الفحص الشامل» | `_start` `:107` ← `controller.runComprehensiveScan(enhanced:)`. سبب التعطيل يظهر نصاً من `_scanBlockReason` `:45` |
| «فحص محسّن UDS (تجريبي)» | متغير محلي؛ معطّل إن لم يدعمه الفيرموير |
| «إلغاء الفحص» | `_cancel` `:146` ← `cancelComprehensiveScan`، ويتوقف بعد الخطوة الحالية |
| الرجوع أثناء الفحص | `_confirmLeaveDuringScan` `:133`؛ الفحص يستمر في الخلفية |
| «طلب تحليل الأكواد» | `controller.analyzeDtcCodes(codes, force: true)` |
| «حفظ الجلسة على الخادم» | `controller.saveLatestHealthScanToServer(scanId:)` مع منع الجلسة الفاشلة أو غير المطابقة |
| «مسح الأكواد» | تأكيدان أحدهما بمربع إقرار، ثم `controller.clearFaultCodes()`؛ ممنوع عند سرعة أكبر من صفر |
| أيقونتا الشريط | `VehicleSystemsScreen`، `DeviceManagementScreen` |

**مبادئ العرض:** «—» تعني لم يُقرأ لا صفراً. النتيجة الجزئية والملغاة والفاشلة لها لافتات واضحة. إذا تغيّرت أكواد المتحكم بعد الفحص تظهر لافتة «النتيجة أقدم من آخر قراءة للأكواد» (`:607`). التقدّم يعرض الخطوات المكتملة فعلاً فقط. الحركة: `ScanPulse` و`AnimatedProgressBar` و`MotionSwitcher` لاسم الخطوة. مفاتيح القائمة `dtc-<code>` و`system-<name>` و`system-state-<name>`.

### أنظمة المركبة `VehicleSystemsScreen`

الملف: `lib/screens/vehicle_systems_screen.dart`

تعرض حالة كل نظام من `lastScanResult`. قبل أي فحص تظهر كل الأنظمة «لم يُفحص» مع زر «فتح الفحص الشامل» (`_openScanner` `:19`). أثناء الفحص يظهر `_ScanningStrip` `:138`، وبعده `_ResultSummary` `:100`. `VehicleSystemsList` `:181` مشتركة مع الفحص الشامل. الأخضر لحالة `noFaults` فقط، وغير المدعوم أو فاشل الاتصال أو غير المفحوص بلون محايد. الأنظمة عرض فقط وليست قابلة للضغط. فتح الفحص من هنا والعودة من هناك إلى الأنظمة يدفعان شاشات جديدة فوق بعضها دون حد.

### سجل تشخيص المركبة وتفاصيل الجلسة

الملف: `lib/screens/vehicle_diagnostic_history_screen.dart`

#### `VehicleDiagnosticHistoryScreen` `:24`

تُفتح من بطاقة المركبة ومن `VehicleHealthRecordScreen`. البيانات من `RemoteHealthRecordRepository.getScanPage` بصفحات من 20.

| الحالة | العرض |
|---|---|
| تحميل | هيكلان `MotionSkeleton` |
| فارغ | `EmptyState.kind(StateKind.empty)` مع إرشاد للحفظ من شاشة الصحة |
| خطأ | `ErrorBanner` بإعادة محاولة لا تمسح ما حُمِّل |
| بيانات | `_SessionCard` `:194` ← `DiagnosticRecordDetailsScreen` |

إجراءات أخرى: سؤال المساعد (للمركبة النشطة فقط)، تحديث، سحب للتحديث، «عرض المزيد» ← `_load`، و«مقارنة الجلسات وتحليلها» عند وجود جلستين ← `AiAnalysisScreen`. تعرض الشاشة لافتة تقول إن السجل البعيد عام ولا يتمتع بخصوصية حساب (`:121`).

#### `DiagnosticRecordDetailsScreen` `:249`

تحمّل الجلسة عبر `getScanData` وتتحقق من تطابق المعرّف والمركبة.

| العنصر | ما يستدعيه |
|---|---|
| «تحليل أكواد الأعطال» | `_analyze` `:351` ← `DtcAnalysisService().analyzeCodes` ثم `updateScanAnalysis` بإصدار `updatedAt` |
| «طباعة تقرير PDF» / «مشاركة أو حفظ PDF» | `_pdf` `:391` ← `DiagnosticReportService().build` ثم `Printing` |
| «تحليل السجل بالذكاء الاصطناعي» | `_analyzeRecordWithAi` `:314`؛ الخدمة الوحيدة المربوطة هي `UnavailableRecordAiAnalysisService`، فالزر يعرض دائماً «غير متاح حالياً» |
| تحديث | `_load` `:282` |

المحتوى التفصيلي يُعرض بأسماء حقول JSON الإنجليزية وقيمها الخام (`vehicleSnapshot`، `sensorReadings`، `rawRecords`...) عند `:535`–`:553` و`:576`–`:588`.

### إدارة الجهاز `DeviceManagementScreen`

الملف: `lib/screens/device_management_screen.dart`

**الغرض:** البحث والاتصال والفصل، وحالة الفيرموير والمركبة، والسجل الفني. تفصل بين اتصال Bluetooth والتواصل مع المركبة.

| # | القسم | الويدجت | الإجراءات |
|---|---|---|---|
| 1 | أخطاء وتنبيه الفيرموير القديم | `ErrorBanner`، `LegacyFirmwareNotice` | إغلاق الخطأ |
| 2 | اتصال Bluetooth | `_BluetoothCard` `:113` | مطفأ ← `c.scan`؛ بلا إذن ← `ble.requestPermissions`؛ «إعادة الاتصال بآخر جهاز» ← `_reconnect` `:52`؛ «فصل الجهاز» ← `confirmDisconnect` ثم `c.disconnect` |
| 3 | البحث | `_DeviceScanCard` `:274` | `c.scan()` (معطّل عند الاتصال)؛ «اتصال» في `_DeviceTile` `:359` ← `c.connect(device)` |
| 4 | كشف البروتوكول | `VehicleConnectionCard` | القسم التالي |
| 5 | الفيرموير والقدرات | `_FirmwareCard` `:457` | عرض |
| 6 | التواصل مع المركبة (`STAT?`) | `_VehicleCommCard` `:629` | `_refreshStatus` `:37` ← `c.refreshDeviceStatus` |
| 7 | إحصاءات الرابط | `_LinkStatsCard` `:774` | عرض |
| 8 | آخر 30 رسالة من سجل BLE | `_CommLogCard` `:843` | نسخ، و`c.clearDebugLogs` |

الحالات: بحث (`ScanPulse`)، لا أجهزة (`EmptyState`)، Bluetooth غير متاح، بيانات غير معروفة بنص «غير معروف». أجهزة Freematics المحتملة أولاً ثم الأقوى إشارة، ومفتاح كل منها `device-<id>`. كل النصوص عربية. معرّف الجهاز (عنوان BLE) يظهر ويُنسخ ضمن السجل.

#### بطاقة كشف البروتوكول `VehicleConnectionCard`

الملف: `lib/screens/vehicle_connection_card.dart`

تستدعي `watchDetection(true)` عند ظهورها وتوقفها عند الإزالة. أربع مراحل في `_PhaseSteps` `:323`: Bluetooth، واجهة التشخيص، البروتوكول، وحدة التحكم.

| العنصر | ما يستدعيه |
|---|---|
| إعادة محاولة الاتصال | `retryVehicleConnection` |
| إعادة الكشف الكامل | `restartProtocolDetection` |
| إعادة ضبط جلسة التشخيص | تأكيد ثم `resetDiagnosticSession` |
| مسح البروتوكول المحفوظ | `_confirmClear` `:58` ← `clearProtocolCache` |
| تصدير سجل الكشف | `_export` `:113` ← `buildDetectionLogReport` ← `_ReportSheet` `:848` (نسخ أو مشاركة PDF) |
| اختيار البروتوكول | `_ManualSelection` `:663` ← `_select` `:84` ← `selectVehicleProtocol`؛ التجريبي يطلب تأكيداً |
| «البروتوكولات المدعومة» | إظهار `_ProtocolList` `:776` |

الحالات: غير متصل، فيرموير لا يدعم الكشف (يطلب 5.2.0)، جارٍ قراءة `DET?`، كشف جارٍ بتقدّم وزمن (`_DetectionProgress` `:429`)، بروتوكول مكتشف (`_DetectedProtocol` `:508`)، فشل مع سبب ونصيحة. مفتاح القائمة المنسدلة `proto-<current>-<count>`.

### التنبيهات `NotificationsScreen`

الملف: `lib/screens/notifications_screen.dart`

تُبنى عبر `buildNotificationsScreen` (`lib/screens/home_widgets/vehicle_overview.dart:531`) التي تمرر المركز والمركبة والحدود والروابط.

| القسم | الويدجت |
|---|---|
| شريط المراقبة | `MonitoringStatusStrip` `:458`؛ نقطته تنبض 6 مرات عند التفعيل فقط |
| التنبيهات الحرجة النشطة (حتى 3) | `_ActiveCriticalPanel` `:619` |
| التصفية: المركبة، الخطورة، الفئة، التاريخ | `_FiltersBar` `:728` |
| القائمة مجمّعة باليوم | `_DayHeader` `:956`، `_NotificationCard` `:1015` |

| العنصر | ما يستدعيه |
|---|---|
| الضغط على بطاقة | `_open` `:210` ← `markRead` ثم `openNotificationLink` |
| السحب بأي اتجاه | `_delete` `:216` ← `center.delete`؛ بلا تراجع |
| «تم الاطلاع» | `center.acknowledge` |
| «اسأل AI» | `openVehicleAssistant` بمرفق التنبيه |
| تعليم الكل كمقروء | `markAllRead(vehicleId:)` |
| «حذف كل التنبيهات» | `_confirmClearAll` `:225` ← `clearAll(vehicleId:)` |
| التفضيلات | `showNotificationPreferencesSheet` `:1414`: مفتاح لكل نوع، مقسّمة إلى محلي ومن الخادم مع الحدود المستخدمة |

الحالات: 3 هياكل تحميل، خطأ تحميل قابل للإغلاق، «لا توجد تنبيهات»، «لا نتائج لهذه التصفية» مع زر مسح، و«زالت الحالة» للمحلول. المفتاح `notification-<id>`. `NotificationBellButton` `:1612` يعرض العدد حتى «99+».

روابط التنبيه (`openNotificationLink`، `lib/screens/home_widgets/vehicle_overview.dart:566`): `fault`، `maintenance`، `baseline`، `device`، `session`، `sensor`، `healthScore`. الأخير يغلق كل الشاشات ويُفترض أن يبدّل إلى تبويب الصحة، لكنه لا يفعل (المشكلة UIA-25).

### المراقبة والتنبيهات `MonitoringSettingsScreen`

الملف: `lib/screens/monitoring_settings_screen.dart`

| القسم | العناصر وما تستدعيه |
|---|---|
| الحالة والوقائع (`_MonitorFacts` `:206`) | آخر فحص، التالي، عدد الفحوصات، آخر تغيّر، آخر قراءة حساسات؛ «—» حين تغيب |
| المراقبة التلقائية | `autoDtcScan` (كل 60 ثانية)، `sensorMonitoring`، `backgroundMonitoring` ← `updateMonitoringPreferences`. الخلفية معطّلة على iOS مع الشرح (`_BackgroundTile` `:262`) |
| تحسين البطارية | «الإعدادات» ← `openBatteryOptimizationSettings`، يظهر فقط حين يكون التحسين مفعّلاً |
| طريقة التنبيه | `systemNotifications`، `sound`، `vibration`، `minSystemSeverity`، `reminderInterval`؛ «منح الإذن» ← `requestNotificationPermission` (`_SystemNotificationsTile` `:318`) |
| أنواع التنبيهات | `showNotificationPreferencesSheet` |
| حدود المركبة (`_ThresholdsEditor` `:388`) | 10 حدود بأزرار زيادة وإنقاص ضمن `AlertThresholds.ranges`؛ «حفظ الحدود» ← `setActiveVehicleThresholds`؛ «إعادة الافتراضي» |

الحالات: لا مركبة (`EmptyState`)، قيم متناقضة (رسالة تذكر الحقول)، آخر خطأ فحص (`ErrorBanner`). حفظ التفضيلات فوري. الشاشة بلا حالة تحميل لأن البيانات محلية. التعديلات غير المحفوظة على الحدود تُفقد عند الخروج بلا تنبيه.

### نموذج المواصفات والمنتقي والصورة والشعار

#### `VehicleSpecForm`

الملف: `lib/widgets/vehicle_spec_form.dart`

`VehicleSpecDraft` `:50` هو `ChangeNotifier` يحمل الاختيار ويُنتج `VehicleSpecs` عبر `toSpecs`. لا يختار محركاً أو جيلاً إلا إن كان الخيار وحيداً. `applyVin` يملأ الفارغ فقط ما لم يطلب المستخدم التطبيق صراحة.

| الخطوة | المفتاح | الإجراء |
|---|---|---|
| 1 الشركة | `spec-make` | `_pickManufacturer` `:751`: الأكثر اختياراً، الشائعة، كل الشركات، أو إدخال يدوي |
| 2 الموديل | `spec-model` | `_pickModel` `:812`؛ `spec-online-models` ← `_searchOnlineModels` `:864` (NHTSA) |
| 3 السنة | `spec-year` | `_pickYear` `:906` |
| 4 الجيل والفئة | — | شرائح أو إدخال يدوي |
| 5 المحرك | `engine:<id>`، `engine-unknown`، `engine-manual` | `selectEngine`، `setEngineUnknown`، `_customEngine` `:959` (مفاتيح الحوار `custom-engine-litres` و`custom-engine-code`) |
| 6 الوقود، 7 ناقل الحركة | — | شرائح اختيار |
| إضافية | `spec-extras` | الهيكل والدفع والسوق |

الحالات: كتالوج قيد التحميل، وكتالوج فاشل مع بقاء القائمة الأساسية، ولا بيانات للجيل أو المحرك. عربي وإنجليزي ما عدا تسميات الحقول الثلاثة الأولى (`:1024`، `:1056`، `:1111`) والسطر `:1127`.

#### `showVehicleItemPickerSheet`

الملف: `lib/widgets/vehicle_picker.dart`

ورقة بحث حي بأقسام وأسماء بديلة وعدّاد نتائج وخيار يدوي (مفتاح `picker-manual-entry`). `VehiclePickerField` `:20` و`VehicleYearPickerField` `:107` إطارا الحقل، و`PickerBadge` `:304` شارة المصدر. نصوص الورقة («ابحث…»، «خيار»، «لا نتائج») عربية فقط.

#### صورة المركبة وشعارها

- `VehicleImageCard` (`lib/widgets/vehicle_image_card.dart:17`): الأولوية للصورة المخصصة ثم صورة Wikimedia Commons ثم أيقونة. هيكل تحميل أثناء الجلب، وشارة «صورة توضيحية للطراز» حين لا تتأكد السنة، وزر معلومات يعرض المصدر والترخيص. مستخدمة أيضاً في شاشة المساعد.
- `VehicleBrandLogo` (`lib/widgets/vehicle_brand_logo.dart:15`): شعار على خلفية فاتحة في الوضعين، وأيقونة بديلة عند الغياب.
- محرر الصورة (`lib/screens/vehicle_image_editor.dart`): `showVehicleImageOptions` (المعرض، الكاميرا، استعادة الافتراضية) ثم `VehicleImageCropScreen`: قص 16:9 وتكبير حتى 5 مرات وتدوير بأرباع ومعاينة، ثم `controller.saveCustomVehicleImage`. حد الملف 20 ميغابايت. رسائل واضحة لرفض الإذن. كل النصوص عربية.

### العناصر المشتركة في `diagnostic_common.dart`

| العنصر | الموقع | الغرض |
|---|---|---|
| `DiagCard` | `lib/screens/diagnostic_common.dart:18` | بطاقة قسم بترويسة أيقونة |
| `DiagInfoRow` | `lib/screens/diagnostic_common.dart:129` | تسمية وقيمة؛ تتكدس عند الضيق أو تكبير الخط فوق 1.3 |
| `DiagTag` | `lib/screens/diagnostic_common.dart:225` | شريحة حالة، تحوّل اللون إلى نسخته المقروءة |
| `DiagNotice` | `lib/screens/diagnostic_common.dart:281` | لافتة معلومة أو تحذير مع إجراء اختياري |
| `LegacyFirmwareNotice` | `lib/screens/diagnostic_common.dart:371` | حدود فيرموير BLE v1 |
| `SeverityTag` | `lib/screens/diagnostic_common.dart:410` | شارة خطورة؛ لا تظهر بلا بيانات |
| `severityToneOf`، `faultSeverityTone` | `lib/screens/diagnostic_common.dart:396` | تحويل الخطورة إلى نبرة لونية |
| `formatDiagNumber`، `formatDiagFlag`، `formatDiagUptime`، `formatDiagAgo` | `lib/screens/diagnostic_common.dart:444` | تنسيقات العرض |
| `vehicleReadFailureMessage` | `lib/screens/diagnostic_common.dart:494` | رسالة فشل قراءة VIN أو العداد |

### قواعد عامة لبقية الشاشات

| القاعدة | التفصيل | المرجع |
|---|---|---|
| اللغة الفعلية | لغة التطبيق مثبّتة على العربية `Locale('ar')`، والاتجاه مفروض `TextDirection.rtl`. كل نص إنجليزي في الكود غير قابل للوصول في التطبيق الحالي | `lib/main.dart:64`، `lib/main.dart:79` |
| المظهر الافتراضي | `ThemeMode.dark` ما لم يُحفظ غيره في المفتاح `app_theme_mode_v1` | `lib/controllers/app_controller.dart:320`، `lib/controllers/app_controller.dart:319` |
| الوصول إلى الحالة | `context.controller` عبر `AppScope` (`InheritedNotifier`): الشاشة التي تستعمله يُعاد بناؤها مع كل `notifyListeners` في `AppController` | `lib/controllers/app_scope.dart:7` |
| التنقل | لا مسارات مسمّاة. كل فتح هو `Navigator.push(MaterialPageRoute)` أو تبويب داخل `MainShell`، عدا شريط المحادثة السريع في الرئيسية فله مسار خاص `_QuickAIRoute` | `lib/screens/main_shell.dart:189` |
| الفاتح والداكن | كل الشاشات تقرأ `Palette.of(context)` وتتبع `themeMode`. الألوان الدلالية المكتوبة `AppColors.*` لا تتبدل مع الوضع (المشكلة UIB-3) | `lib/theme/app_colors.dart:299` |
| تقليل الحركة | `AppPolicies` يضبط `MediaQuery.disableAnimations` عند إعداد النظام، أو خيار التطبيق، أو سرعة حديثة ≥ 5 كم/س | `lib/main.dart:352`، `lib/controllers/app_controller.dart:340` |
| تكبير الخط | محصور بين 1.0 و1.6 | `lib/main.dart:359` |
| التقارير والتواريخ | `formatRecordTime` ينسّق بالعربية دائماً: `EEEE d MMMM yyyy • HH:mm` | `lib/widgets/common.dart:1168` |

### شاشة سجل الرحلات — `TripsScreen`

| البند | القيمة |
|---|---|
| الاسم المعروض | «سجل الرحلات» (لا نسخة إنجليزية للعنوان). اسم الأداة: «الرحلات» / Trips |
| الملف | `lib/screens/trips_screen.dart:22` (`StatelessWidget`، يستقبل `TripLogController` و`vehicleLabel`) |
| كيف تُفتح | أداة `trips` في `appTools()` (`lib/screens/home_widgets/vehicle_overview.dart:385`)، وبطاقة `TripsToolCard` في الرئيسية، وإجراء/مصدر المساعد (`lib/screens/assistant_navigation.dart:241`، `lib/screens/assistant_navigation.dart:351`) |
| الغرض | عرض الرحلة الجارية والرحلات المحفوظة وحالة اكتمالها، وبدء/إنهاء يدوي، وحذف رحلة أو مسارات |
| مصدر البيانات | `TripLogController`: `trips`، `activeTrip`، `totals`، `error`، `warning`، `lastSampleAt`، `maxGap` |

**الأقسام بالترتيب البصري**

| # | القسم | الصنف | السطر |
|---|---|---|---|
| 1 | شريط العنوان: تحديث + معلومات الصفحة | `AppBar`، `PageInformationButton(PageInfo.trips)` | `:33` |
| 2 | اسم المركبة | `Text` | `:111` |
| 3 | خطأ قابل للإغلاق | `ErrorBanner` | `:123` |
| 4 | تنبيه قابل للإغلاق | `_NoticeBanner` | `:885` |
| 5أ | رحلة جارية: نقطة خضراء، وقت البدء، ثلاث `MetricTile` (المدة، المسافة، السرعة القصوى)، سطر حالة، زر إنهاء | `_ActiveTripCard` | `:212` |
| 5ب | لا رحلة جارية: شرح وزر بدء يدوي | `_IdleRecorderCard` | `:371` |
| 6 | المجاميع (مسافة، رحلات محتسبة، مدة القيادة) عند وجود رحلات | `_TotalsCard` | `:420` |
| 7 | «الرحلات المسجّلة» (الأحدث أولاً) | `SectionHeader` ثم `_TripTile` | `:149`، `:494` |
| 8 | «حذف كل المسارات» | `TripRoutesDeleteButton` | `lib/screens/trip_details_cards.dart:436` |

**العناصر التفاعلية**

| العنصر | ما يستدعيه |
|---|---|
| زر التحديث والسحب للتحديث | `controller.load(vehicleId)` (`:41`، `:107`)، معطّل أثناء `loading` |
| «بدء رحلة يدوياً» | `controller.startTrip` (`:399`)، متاح فقط عند `controller.ready` |
| «إنهاء الرحلة» | `controller.stopTrip()` (`:349`) ثم `showFeedback`؛ يعود الزر فعّالاً عند الفشل |
| ضغط بطاقة رحلة أو «التفاصيل» | `showTripDetails` (`:170`، `:647`) |
| «حذف الرحلة» من القائمة | `_confirmDelete` (`:181`) ثم `controller.deleteTrip(trip.id)` |

**الحالات:** بلا مركبة → `EmptyState` «لم تُختر مركبة» (`:58`). تحميل أول → `CircularProgressIndicator` مع نص (`:68`). فشل التحميل → `ErrorBanner` و`EmptyState` مع «إعادة المحاولة» (`:81`). بلا رحلات → `EmptyState` مضغوطة (`:157`). قراءات متوقفة: إن تجاوز عمر آخر عينة `controller.maxGap` (10 ثوانٍ) يظهر تحذير أن الفترة لن تُحتسب (`:251`، `:328`). قيمة غير متاحة → «—» أو «المسافة غير متاحة».

**الحركة:** `MotionEntrance` للبطاقتين الأوليين، `MotionPress` لبطاقات الرحلات، ومؤقّت كل ثانية لتحديث المدة المعروضة فقط، يُلغى في `dispose` (`:230`، `:237`). **المفاتيح:** `page-info:trips` و`trip-route-delete-all` فقط؛ لا مفاتيح لأزرار البدء والإنهاء ولا لبطاقات الرحلات.

#### ورقة تفاصيل الرحلة — `showTripDetails`

ورقة سفلية بارتفاع أقصى 85٪ (`lib/screens/trips_screen.dart:647`). ترتيب المحتوى:

| # | القسم | الصنف / المرجع |
|---|---|---|
| 1 | التاريخ + `PageInformationButton` + شارة الاكتمال | `CompletenessChip` — `lib/screens/trips_screen.dart:590` |
| 2 | «اسأل AI» (لرحلات المركبة النشطة فقط) | `AskAssistantButton(source: 'trip_details')` — `lib/screens/trips_screen.dart:684` |
| 3 | أهم الأرقام | `TripSummaryCard` — `lib/screens/trip_details_cards.dart:25` |
| 4 | زر «عرض المسار» / View Route وسبب تعطيله | `TripRouteSection` و`ViewTripRouteButton` — `lib/screens/trip_details_cards.dart:71`، `lib/screens/trip_details_cards.dart:110` |
| 5 | عداد البداية والنهاية وما أُضيف | `TripOdometerSummaryCard` — `lib/screens/trip_details_cards.dart:130` |
| 6 | الوقود (يحسبه `TripFuelConsumptionCalculator`، مع شارة «تقدير») | `TripFuelSummaryCard` — `lib/screens/trip_details_cards.dart:176` |
| 7 | اكتمال البيانات: التسجيل، سبب الانتهاء، المسار، الوقود، المزامنة | `TripDataCompletenessIndicator` — `lib/screens/trip_details_cards.dart:235`، و`TripSyncStatusIndicator` — `lib/screens/trip_details_cards.dart:312` |
| 8 | الوقت، المسافة والسرعة، حرارة المحرك | `TripDetailSection` + `TripDetailRow` — `lib/screens/trip_details_cards.dart:509`، `lib/screens/trip_details_cards.dart:489` |
| 9 | ظروف التشغيل | `_ConditionsSection` — `lib/screens/trips_screen.dart:776` |
| 10 | الأعطال والقراءات غير الطبيعية | `_DtcSection` — `lib/screens/trips_screen.dart:809` |
| 11 | جودة البيانات | `TripDetailSection` — `lib/screens/trips_screen.dart:763` |

كل صف بلا قيمة يعرض «غير متاح» مع `reason` (`lib/screens/trip_details_cards.dart:595`). دوال التنسيق المشتركة: `formatTripDuration` و`formatKm` و`formatPercent` (`lib/screens/trips_screen.dart:961`–`974`). حذف كل المسارات: `_deleteAll` (`lib/screens/trip_details_cards.dart:441`) يستدعي بعد التأكيد `app.tripRoutes.deleteAll(vehicleId)` ثم `app.streetTiles.clearCache()`؛ ويظهر الزر فقط إن وُجدت رحلة لها مسار (`lib/screens/trip_details_cards.dart:471`).

### شاشة مسار الرحلة — `TripRouteScreen`

| البند | القيمة |
|---|---|
| الاسم المعروض | «مسار الرحلة» / Trip route |
| الملف | `lib/screens/trip_route_screen.dart:74` |
| كيف تُفتح | `openTripRoute(context, trip)` (`:70`) من `ViewTripRouteButton` فقط |
| الغرض | رسم المسار المسجّل من نقاط جهاز Freematics بإسقاط مركاتور، مع خريطة شوارع اختيارية بموافقة |
| مصدر البيانات | `controller.tripRoutes.loadRoute(vehicleId, tripId, endedAt:)` (`:95`)، و`controller.streetTiles` (`StreetTileService`) |

**الأقسام:** `AppBar` مع `PageInformationButton(PageInfo.tripRoute)` (`:148`) → `TripRouteMap` (`:321`) → `_RouteFooter` بالمسافة والمدة وملاحظة الانقطاع (`:187`). داخل الخريطة من الأسفل إلى الأعلى: `TripStreetLayer`، ثم `_RoutePainter` (`:801`)، ثم `InteractiveViewer` (تكبير 0.5–40، `:422`)، ثم `TripEndMarker` (`:638`) و`TripStartMarker` (`:614`) و`_ScaleBar` (`:745`) و`_Attribution` (`:583`)، ثم أزرار التحكم.

| العنصر | ما يستدعيه | المفتاح |
|---|---|---|
| `TripStreetToggle` (`:545`) | `_toggleStreets` (`:116`): أول مرة حوار موافقة ثم `streets.setEnabled(true)`، وبعدها إظهار/إخفاء مباشر | `trip-street-toggle`، وزر الموافقة `trip-street-consent` |
| `FitTripRouteButton` (`:518`) | `_fitRoute` (`:365`) يعيد العرض الكامل | `fit-trip-route` |
| السحب والتكبير | `TransformationController`؛ يبدأ التفاعل بإيقاف حركة الملاءمة (`:427`) | `trip-route-map`، `trip-route-paint` |

**الحالات:** تحميل → دائرة انتظار (`:160`). مسار غير قابل للرسم → `EmptyState` «لا مسار لهذه الرحلة» (`:166`). أخطاء القراءة لا تُعرض كخطأ: `loadRoute` يبتلعها ويعيد مساراً فارغاً، فتظهر الحالة الفارغة نفسها (`lib/services/trip_route_tracking_service.dart:247`). انقطاع الموقع → فراغ وطرفان بدائرة مفرغة (`:857`). فشل الشوارع → «تعذّر تحميل الشوارع» بجانب المصدر (`:601`).

**الاتجاه والمظهر:** الخريطة مفروضة LTR لأن الشرق يميناً دائماً (`:387`). في الوضع الداكن تُقلب ألوان المربعات إلى رمادي عبر `ColorFilter.matrix` (`lib/screens/trip_street_layer.dart:125`). **الحركة:** `AnimationController` بمدة `AppMotion.page`، وقفزة مباشرة عند تقليل الحركة (`:367`).

`TripStreetLayer` (`lib/screens/trip_street_layer.dart:68`) يطلب المربعات الظاهرة فقط بعد استقرار العرض 200 ms (`lib/screens/trip_street_layer.dart:86`)، بحد 40 مربعاً (`maxTiles`)، ويعرض مربعاً أكبر محفوظاً ريثما يصل المطلوب (حتى 4 مستويات أعلى). الدالتان العامتان `streetTileRect` و`visibleStreetTiles` مختبرتان في `test/street_map_test.dart`.

### شاشة مركز الصيانة — `MaintenanceCenterScreen`

| البند | القيمة |
|---|---|
| الاسم المعروض | «مركز الصيانة» / اسم الأداة الإنجليزي Maintenance Center |
| الملف | `lib/screens/maintenance_center_screen.dart:22` |
| كيف تُفتح | `openMaintenanceCenter(context, updateOdometer:)` و`appTools()` عبر `_MaintenanceRoute` (`lib/screens/home_widgets/vehicle_overview.dart:463`، `lib/screens/home_widgets/vehicle_overview.dart:472`)؛ ومن تنبيه صيانة عبر `openNotificationLink` (`lib/screens/home_widgets/vehicle_overview.dart:574`) |
| الغرض | العداد، البنود المستحقة والقريبة، الجدول الكامل، سجل الصيانة |
| مصدر البيانات | `MaintenanceCenterController` (`statuses`، `items`، `currentOdometer`، `averageDailyKm`)، و`history` = `healthMaintenance` المرشّح حسب المركبة، و`odometerSync` |

**الأقسام بالترتيب:** لافتة تقدّم/خطأ (`:199`) ← تحذير العداد `_WarningBanner` (`:854`) ← `_OdometerCard` (`:975`) وداخلها `_OdometerSyncRow` (`:1102`) ← `_SummaryStrip` بأربع خلايا: متأخر، مستحق الآن، قريب، ضمن الموعد (`:769`) ← «مستحق أو متأخر» و«يقترب موعده» بصفوف `_DueRow` (`:1157`) ← «جدول الصيانة الكامل» ببطاقات `_PlanItemCard` (`:1212`) ثم البنود المعطّلة بشفافية 0.7 ← «سجل الصيانة» ببطاقات `_HistoryTile` (`:1447`)، أول 10 ثم «عرض الكل».

| العنصر | ما يستدعيه | المفتاح |
|---|---|---|
| «اسأل AI» (الشريط، وقائمة البند) | `widget.onAskAssistant(null أو item.id)` (`:103`، `:319`) | — |
| إضافة بند (الشريط، الترويسة، الحالة الفارغة) | `_openItemDialog()` (`:388`) → `_PlanItemDialog` (`:1580`) → `controller.addItem` / `updateItem` (`:1731`) | — |
| «إضافة البنود الافتراضية العامة» | `_confirmDefaults` (`:493`) → `addSuggestedDefaults()` | — |
| «كيف يُحسب الاستحقاق؟» وزر المعلومات | `showPageInformation(PageInfo.maintenance)` (`:119`) — مدخلان للمحتوى نفسه | `page-info:maintenance` |
| «تحديث يدوي» للعداد | `_openOdometerDialog` (`:410`) → `_OdometerDialog` (`:2183`) → `recordOdometer` (`:453`) | — |
| «قراءة العداد من السيارة» | `app.readOdometerFromVehicle()` (`:421`) | `odometer-read-from-vehicle` |
| إنقاص العداد | `_OdometerDecreaseDialog` (`:2066`) بسبب إلزامي، ويُحفظ المصدر `manual` | `odometer-decrease-other`، `odometer-decrease-confirm` |
| «سجل التحديثات» | `showOdometerUpdateHistory` (`:1144`) | `odometer-history` |
| «تسجيل» / «تسجيل صيانة» | `_openServicedDialog` (`:398`) → `_MarkServicedDialog` (`:1896`) → `markServiced` (`:1969`) | — |
| إيقاف/تفعيل المتابعة، حذف | `setItemEnabled` (`:315`)، `_confirmRemove` (`:466`) → `removeItem` | — |
| سحب للتحديث | `controller.load(vehicleId)` (`:194`) | — |

**الحالات:** بلا مركبة (`:152`)، تحميل بهياكل `SkeletonList` (`:168`)، بلا خطة (`:239`)، بلا سجل (`:358`)، بند «بيانات غير كافية» مع أسبابه (`:1414`)، قراءة تقديرية معلَّمة (`:1077`)، تحديث في الخلفية بشريط 2 بكسل. **الحركة:** `MotionEntrance`، `AnimatedNumber`، `AnimatedProgressBar`. **الإدخال:** يقبل الأرقام العربية عبر `parseLocalizedNumber` (`:755`).

الدوال العامة التي تعيد الرئيسية استعمالها: `maintenanceStateColor` (`:650`)، `maintenanceStateIcon` (`:654`)، `maintenanceCategoryIcon` (`:657`)، `maintenanceRemainingText` (`:662`، ولها صيغة إنجليزية).

### شاشة خط الأساس الصحي — `BaselineScreen`

| البند | القيمة |
|---|---|
| الاسم المعروض | «خط الأساس الصحي»؛ اسم الأداة «خط الأساس» / Baseline |
| الملف | `lib/screens/baseline_screen.dart:24` |
| كيف تُفتح | أداة `baseline` (`lib/screens/home_widgets/vehicle_overview.dart:396`)، وتنبيه خط الأساس (`lib/screens/home_widgets/vehicle_overview.dart:578`)، ومصدر/إجراء المساعد |
| الغرض | فصل نتيجة الخادم عن الجمع المحلي وعن مقارنة وصفية بلا حكم |
| مصدر البيانات | `BaselineController` (`remote`، `remoteState`، `aggregates`، `completeness`، `preliminary`، `latestSample`) |

| # | القسم | الصنف | السطر |
|---|---|---|---|
| 1 | الشريط: مساعد، تحديث من الخادم، معلومات | `AskAssistantButton(source: 'vehicle_health_baseline')`، `IconButton` → `refreshRemote()` | `:44`، `:58` |
| 2 | لافتات تحميل/إرسال | `ErrorBanner` (`loadWarning`، `submitError`) | `:139`، `:146` |
| 3 | «خط الأساس لدى الخادم» | `_BackendCard` ← `_RemoteDetails`، `_DeviationTile`، `_DeviationBar`، `_RepairComparisonView` | `:179`، `:257`، `:351`، `:1222`، `:455` |
| 4 | «الجمع المحلي على هذا الجهاز» | `_LocalCollectionCard` ← أربع `MetricTile` و`_StatsRow`، و`ExpansionTile` لقراءات الأعطال | `:538`، `:696`، `:673` |
| 5 | «مقارنة محلية أولية» | `_PreliminaryCard` ← `_PreliminaryTile` مع `SensorSparkline` عند قيمتين فأكثر | `:779`، `:866` |
| 6 | «الإجراءات» | `_ActionsCard` | `:947` |

| الإجراء | ما يستدعيه |
|---|---|
| «إرسال بيانات الجمع إلى الخادم» | `_submit` → `controller.submitNow()` (`:953`)؛ يتطلب `submitConfigured && canSubmit` |
| «تحديث نتيجة الخادم»، زر الشريط، السحب للتحديث | `controller.refreshRemote()` (`:1043`، `:63`، `:170`) |
| «إعادة ضبط نافذة الجمع الحالية» | `_confirmReset` (`:963`) → `resetCurrentWindow()` |
| «إعادة المحاولة» عند فشل التحميل | `controller.load(vehicleId)` (`:111`) |

**الحالات:** خمس حالات خادم صريحة (`notConfigured`، `neverFetched`، `loading`، `unavailable`، `available`، `:199`)؛ نسخة محفوظة تُعلَّم «قد تكون قديمة» (`:236`)؛ قراءة حية قديمة تمنع المقارنة (`:797`)؛ ظرف غير مستقر (`:803`)؛ «غير مُعلن» يختلف عن 0٪ (`:1195`). **الاتجاه:** `_DeviationBar` مفروض LTR لأن السالب يساراً (`:1294`). **المفاتيح:** `page-info:baseline` فقط.

### شاشة صحة المركبة — `HealthScreen`

| البند | القيمة |
|---|---|
| الاسم المعروض | «صحة المركبة»؛ التبويب «الصحة» / Health |
| الملف | `lib/screens/health_screen.dart:24` |
| كيف تُفتح | الأدوات ← «الصحة»، و`openHealth(context)` |
| الغرض | تقييم محلي من بيانات محفوظة، ودرجة خادم منفصلة، وسجلات الأكواد والصيانة والجلسات |
| مصدر البيانات | `AppController`: `healthAssessment`، `healthDtcRecords`، `healthReadings`، `healthMaintenance`، `healthScans`، `remoteHealthScore` |

| # | القسم | الصنف | السطر |
|---|---|---|---|
| 1 | نظرة عامة: حلقة الدرجة، الحالة، التغطية، الثقة | `_OverviewCard` ← `_ScoreRing` (غلاف `ScoreRing`)، `_PercentBar` | `:436`، `:567`، `:584` |
| 2 | درجة الخادم | `RemoteHealthScoreCard` | `lib/widgets/remote_health_score_card.dart:20` |
| 3 | سؤال المساعد | `AskAssistantButton(source: 'vehicle_health_score')` | `:170` |
| 4 | أربعة أعداد | `_QuickStats` ← `_MiniStat` | `:632` |
| 5 | فحص جديد / تسجيل حي | `_ActionRow` | `:723` |
| 6 | «التقرير والحفظ» | `DiagCard` بثلاثة أزرار | `:189` |
| 7 | ملاحظات وتنبيهات (أول 8) | `_FindingCard` | `:1010` |
| 8 | تقييم الأنظمة (عمودان، أو 3 عند عرض ≥ 520) | `_SystemsGrid` ← `_SystemCard` | `:782`، `:808` |
| 9 | اتجاهات الحساسات (أول 6، آخر 80 قراءة) | `_TrendCard` + `SensorSparkline` | `:1152` |
| 10 | سجل أكواد الأعطال (التاريخي حتى 20) | `_DtcTimeline` ← `_DtcRow` | `:1238` |
| 11 | سجل الصيانة والإصلاح (أول 10) | `_MaintenanceSection` ← `_MaintenanceCard` | `:1387`، `:1554` |
| 12 | جلسات الفحص (آخر 5) | `_ScanSessions` | `:1751` |

| العنصر | ما يستدعيه |
|---|---|
| تحديث / سحب للتحديث | `loadHealthData()` (`:40`، `:157`) |
| «المنهجية والقيود» وزر المعلومات | `showPageInformation(PageInfo.health, extra: _methodology)` (`:47`، `:65`) |
| «حذف سجل هذه المركبة» | `_confirmDelete` (`:400`) → `deleteHealthRecord()` |
| «فحص أعطال جديد» | `runHealthScan()` (`:738`) |
| «تسجيل قراءات حية» / «إيقاف التسجيل» | `toggleLive(!liveEnabled)` (`:759`)، معطّل دون اتصال |
| «معاينة وطباعة تقرير الصحة PDF» | `generateReportPdf()` ثم `Printing.layoutPdf` (`:201`، `:241`) |
| «حفظ جلسة الفحص على الجهاز» / «على الخادم» | `saveLatestHealthScanOnDevice()` (`:261`)، `saveLatestHealthScanToServer()` (`:292`) |
| بطاقة نظام | `_showSystemDetails` (`:900`): ورقة `DraggableScrollableSheet` |
| إضافة سجل صيانة / تحقق / حذف | `addMaintenanceRecord` (`:1524`)، `verifyMaintenanceRecord` (`:1733`)، `deleteMaintenanceRecord` (`:1611`) |

**الحالات:** هياكل تحميل (`:94`)، فشل بـ`EmptyState.kind(StateKind.error)` (`:121`)، «لا يوجد تقييم صحي بعد» (`:136`)، درجة غير متاحة «—» مع سبب (`:504`). يظهر شريط 2 بكسل أثناء الفحص (`:82`). **ملاحظة ظاهرة للمستخدم:** «خدمة سجل الفحص البعيدة عامة حالياً ولا توفر خصوصية الحساب» (`:319`).

#### بطاقة درجة الخادم — `RemoteHealthScoreCard`

تعرض الدرجة المعلنة من الخادم فقط، منفصلة عن «تقدير محلي» (`_LocalEstimate`، `lib/widgets/remote_health_score_card.dart:454`). حالاتها: بلا مركبة، غير منشورة على الخادم (محايدة)، خطأ مع إعادة محاولة، لا درجة بعد، بيانات غير كافية، درجة كاملة `_ScoreBody` (`lib/widgets/remote_health_score_card.dart:189`) مع `_SystemRow` و`_FactorRow` والتوصيات والقيود و`SensorSparkline` عند نقطتين فأكثر. زر التحديث → `refreshRemoteHealthScore()` (`lib/widgets/remote_health_score_card.dart:76`). مختبرة في `test/ai_reports_sync_screens_test.dart`.

### شاشة سجل صحة المركبة (الخادم) — `VehicleHealthRecordScreen`

| البند | القيمة |
|---|---|
| الاسم المعروض | «سجل صحة المركبة»؛ زرها في بطاقة المركبة «سجل الصحة» / Health record |
| الملف | `lib/screens/vehicle_health_record_screen.dart:12` |
| كيف تُفتح | `HomeVehicleCard` (`lib/screens/home_widgets/vehicle_card.dart:256`) |
| مصدر البيانات | خمسة طلبات متوازية من `RemoteHealthRecordRepository` بمعرّف `vehicle:<id>`: `getProfile`، `getDtcRecords`، `getReadings(limit: 2000)`، `getMaintenance`، `getScanPage` (`:42`) |

خمس بطاقات مستقلة عبر `_section` (`:65`): ملف الصحة، سجل الأكواد، قراءات الحساسات، سجل الصيانة، جلسات الفحص (أحدث 20). لكل قسم هيكل تحميل وخطأ ونص فراغ خاص، وتحقق من أن `vehicleId` يطابق المركبة المختارة (`:142`، `:178`، `:199`، `:216`). الأزرار: تحديث → `_refresh` (`:60`)، و«عرض جلسات التشخيص المحفوظة» → `VehicleDiagnosticHistoryScreen` (`:233`). نص ثابت أعلى الشاشة يذكر أن بيانات الخادم عامة (`:135`). الحركة: `MotionSwitcher`. لا مفاتيح ولا زر معلومات.

### شاشة سجل التشخيص المحلي — `HistoryScreen`

| البند | القيمة |
|---|---|
| الاسم المعروض | «سجل التشخيص»؛ زرها «السجل» / History |
| الملف | `lib/screens/history_screen.dart:16` |
| كيف تُفتح | `HeaderHistoryButton` في شريط الرئيسية (`lib/screens/home_widgets/quick_ai_bar.dart:257`) |
| مصدر البيانات | `controller.history` (`InspectionRecord`، أحدث 100: `lib/controllers/app_controller.dart:891`) |

حقل بحث بمهلة 300 ms (`:38`) يشمل العنوان والنتيجة والرد الخام والتاريخ، ثم قائمة `_RecordTile` (`:225`): أول 10 ثم «عرض المزيد» (`:204`). بطاقات فحص الأعطال تستخرج الأكواد عبر `ObdParser.parseDtc` وتميّز «نتيجة غير مكتملة» (`:236`، `:242`). الضغط يفتح `_openDetails` (`:397`) بالنتيجة والرد الخام LTR وزر نسخ. «مسح السجل» → `confirmAction` ثم `clearHistory()` (`:85`)؛ سحب للتحديث → `loadHistory` (`:193`).

**الحالات:** هياكل تحميل، خطأ مع إعادة محاولة، فراغ، لا نتائج مطابقة (`:138`، `:150`، `:164`، `:177`). لا مفاتيح داخل الشاشة.

### شاشة مركز التقارير — `ReportsCenterScreen`

| البند | القيمة |
|---|---|
| الاسم المعروض | «مركز التقارير» / Reports |
| الملف | `lib/screens/reports_center_screen.dart:24` |
| كيف تُفتح | أداة `reports` (`lib/screens/home_widgets/vehicle_overview.dart:358`)، وإجراء/مصدر المساعد |
| مصدر البيانات | `AppController`: `hasReadDtc`، `maintenanceReportSections()`، `baselineReportSections()`، `healthMaintenance`، `multiAnalysisResult`، `healthScans` |

ثلاث فئات في `_categories` (`:472`) وكل تقرير `_ReportTile` (`:498`) بمفتاح `report-action-<type>` (`:605`):

| الفئة | التقارير (`ReportType`) | شرط الإتاحة | الإجراء |
|---|---|---|---|
| الفحص والأعطال | `quick`، `comprehensive`، `dtc` | فحص أكواد في هذه الجلسة | `showReportOptionsSheet` ثم `openPdfPreview` |
| | `prePostRepair` | وجود سجل صيانة | `_pickRepair` (`:315`) ثم الخيارات والمعاينة |
| التحليل الذكي | `aiAnalysis`، `multiSession` | مركبة مسجّلة | فتح `AiAnalysisScreen` |
| الصحة والصيانة | `vehicleHealth` | فحص أكواد | كالأول |
| | `maintenance`، `baseline` | وجود بيانات فعلية | `generateSectionReport` |

النوع غير المتاح يبقى ظاهراً مع سببه (`_availability`، `:169`). زر «اسأل AI» يظهر عند توفر تقرير حالي (`:437`). أثناء التوليد شريط تقدّم ونص (`:417`). عند نقص الشروحات يُسأل المستخدم (`_scanReport`، `:287`).

#### معاينة التقرير — `ReportPreviewPage` وورقة الخيارات

`openPdfPreview` (`lib/screens/report_preview.dart:18`) يفتح `ReportPreviewPage` (`lib/screens/report_preview.dart:44`) التي تستدعي `build` بعد أول إطار. حالاتها: توليد مع `ScanPulse` (`lib/screens/report_preview.dart:113`)، فشل مع «إعادة المحاولة» و«رجوع» (`lib/screens/report_preview.dart:143`)، نجاح عبر `PdfPreview` من حزمة `printing` (`lib/screens/report_preview.dart:168`، طباعة ومشاركة). اسم الملف `DriveScope-<slug>-<yyyy-mm-dd>.pdf` (`lib/screens/report_preview.dart:36`).

`showReportOptionsSheet` (`lib/screens/report_preview.dart:306`): «إخفاء رقم الهيكل جزئياً» و«إخفاء اسم المركبة»، ومفاتيح محتوى حسب النوع (`_includeOptionsFor`، `lib/screens/report_preview.dart:197`). القيمة الافتراضية للإخفاء هي **إيقاف** (`lib/services/report_service.dart:170`). لا اختبار مباشر لهاتين الواجهتين.

### شاشة حالة المزامنة — `SyncStatusScreen`

| البند | القيمة |
|---|---|
| الاسم المعروض | «حالة المزامنة»؛ اسم الأداة «المزامنة مع الخادم» / Server Sync |
| الملف | `lib/screens/sync_status_screen.dart:18` |
| كيف تُفتح | أداة `sync` (`lib/screens/home_widgets/vehicle_overview.dart:426`) |
| مصدر البيانات | `controller.outbox` (`PendingSubmissionQueue`): `items`، `failed`، `flushing`، `loadIssue`، `warning` |

**الأقسام:** لافتتا `loadIssue` و`warning` (`_DismissibleNotice`، `:218`) ← `_SummaryCard` بعدّادين وزر «مزامنة الآن» (`:250`) ← «رفضها الخادم» ← «بانتظار الإرسال»، ببطاقات `_SubmissionCard` (`:345`): النوع، المركبة، الإنشاء، المحاولات، المحاولة التالية، آخر خطأ مع نصه التقني، وشارة «الواجهة غير منشورة بعد» عند `endpointUnavailable`/404/405/501 (`:337`).

**الإجراءات:** «مزامنة الآن» → `_syncNow` → `syncPendingSubmissions()` (`:46`)؛ «إعادة المحاولة» → `outbox.retryFailed` (`:60`)؛ «حذف» → حوار ثم `outbox.discard` (`:94`). الحذف متاح للعناصر المرفوضة فقط. **الحالات:** قراءة القائمة بهياكل (`:193`)، فراغ (`:155`). مختبرة في `test/ai_reports_sync_screens_test.dart`.

### شاشة الإعدادات — `SettingsScreen`

| البند | القيمة |
|---|---|
| الاسم المعروض | «الإعدادات» / التبويب Settings |
| الملف | `lib/screens/settings_screen.dart:14` |
| كيف تُفتح | التبويب الأخير (الفهرس 4 مكتوب رقماً) `lib/screens/main_shell.dart:202` |

| القسم | العنصر | ما يستدعيه |
|---|---|---|
| المظهر | ثلاث `_ThemeOptionTile` (`:406`): الفاتح، الداكن، حسب النظام | `setThemeMode(mode)` (`:152`) |
| المظهر والتخصيص | بطاقة تفتح `AppearanceScreen`: أطقم جاهزة، ألوان خاصة، ومعاينة قبل التطبيق (2026-12-16، التفاصيل في `THEME_CUSTOMIZATION_IMPLEMENTATION.md`) | `applyAppearance(mode, settings)` |
| الحركة وسهولة الاستخدام | مفتاح «تقليل الحركة»، معطّل إن فعّله النظام، مع سطر يوضح أثر حركة المركبة | `setReduceMotion` (`:193`)؛ المفتاح `ui_reduce_motion_v1` |
| | مفتاح «الاهتزاز اللمسي» | `setHapticsEnabled` (`:203`)؛ المفتاح `ui_haptics_v1` |
| المراقبة والتنبيهات | سطر يعرض `monitoringStatus.status.label` | فتح `MonitoringSettingsScreen` (`:75`) |
| أدوات فنية (مطوية في `MotionExpandable`) | المنفذ اليدوي ELM327 (`:214`) | `sendManualCommand` (`:291`) ثم `showResultSheet` |
| | سجل BLE: آخر 60 سطراً (`:325`) | «مسح السجل» → `clearDebugLogs()` (`:363`) |
| حول | الإصدار نصاً ثابتاً `0.1.0+1` (`:109`) | — |

لا يوجد اختيار لغة ولا وحدات قياس ولا حساب مستخدم. أوامر المنفذ اليدوي معطّلة دون اتصال مع شرح السبب (`:275`).

### المساعد الذكي: الصفحة الرئيسية — `VehicleAssistantScreen` (بنية الواجهة فقط)

| البند | القيمة |
|---|---|
| الاسم المعروض | «اسأل AI» / Ask AI |
| الملف | `lib/screens/vehicle_assistant_screen.dart:110` |
| كيف تُفتح | تبويب `kAssistantTabIndex = 3`، ويُبنى عند أول زيارة (`lib/screens/main_shell.dart:198`)؛ أداة `ai_assistant`؛ `openVehicleAssistant` (`:33`) الذي يفتح المحادثة مباشرة إن وُجد مرفق أو سؤال |
| مصدر البيانات | `controller.assistant` (`VehicleAssistantController`) و`controller.assistantOverview()` |

**الأقسام:** `_OverviewCard` (`:234`، تضم `VehicleImageCard`) ← زر «محادثة جديدة» → `_newConversation` (`:160`) ← `_SuggestionsCard` (`:311`) ← `_ConversationsCard` (`:371`) ببحث و`_ConversationTile` (`:461`) وقائمة إعادة تسمية/حذف ← `DiagNotice` إخلاء مسؤولية. التحديث بالسحب → `_refresh` (`:131`).

**الحالات:** بلا مركبة، هياكل تحميل، خطأ `_IssueView` (`:589`) بأيقونة حسب نوع المشكلة، فراغ، «البحث يشمل المحادثات المحمّلة فقط» (`:441`).

`AskAssistantButton` (`:57`) هو الزر الموحّد المستعمل في الشاشات الأخرى، بصيغة كاملة أو أيقونة `compact`. يبني المرفقات لحظة الضغط ولا يرسل تلقائياً.

### شاشة المحادثة — `AssistantConversationScreen` (بنية الواجهة فقط)

الملف `lib/screens/vehicle_assistant_screen.dart:634`. العنوان هو اسم المحادثة أو «محادثة جديدة» / New conversation.

| المنطقة | المحتوى |
|---|---|
| الشريط | محادثة جديدة → `startNewConversation()` (`:770`)؛ قائمة إعادة تسمية/حذف (`:775`، بلا `tooltip`) |
| التنبيهات `_buildNotices` (`:815`) | سبب غياب البيانات الحية (قابل للإخفاء)، وخطأ الإرسال مع `retry` و`clearSendIssue` |
| الرسائل `_buildMessages` (`:875`) | `_UserBubble` (`:999`) و`_AssistantBubble` (`:1090`)؛ «تحميل رسائل أقدم» → `loadOlderMessages` |
| داخل رد المساعد | `AIAssistantResponseRenderer`: خلاصة، بطاقات أعطال وصيانة، ثم «إظهار المزيد»: إجراءات `_ActionsBlock` (`:1476`)، أقسام، رسوم، مصادر `_SourcesBlock` (`:1430`)، مؤشرات `AssistantMetaChips`، وأدوات `_Toolbar` (`:1530`): نسخ، مشاركة PDF (`shareAssistantAnswer`، `:1716`)، إعادة توليد، تقييم `_FeedbackSheet` (`:1648`) |
| الإدخال `_Composer` (`:1758`) | مرفقات `AssistantAttachmentChip`، زر الإرفاق → `showAssistantAttachSheet` (`:1866`)، حقل 1–5 أسطر، `AssistantSendButton` |

**الحالات:** المحادثة غير موجودة، تحميل، فارغة مع اقتراحات، انتظار بشريط تقدّم ومرحلة، بث جارٍ، فشل/إلغاء/رد ناقص، بيانات غير كافية. **الحركة:** `MotionEntrance` لآخر رسالتين فقط (`:959`) بمفتاح `msg-<id>`؛ التمرير التلقائي عند رسالة جديدة أو إن كان المستخدم قرب الأسفل بأقل من 160 بكسل (`:718`). **الاتجاه:** كل فقاعة حسب أول حرف قوي (`AssistantMarkdown.directionOf`).

### شاشة التحليل الذكي للجلسات — `AiAnalysisScreen` (بنية الواجهة فقط)

| البند | القيمة |
|---|---|
| الاسم المعروض | «التحليل الذكي للجلسات»؛ اسم الأداة الإنجليزي AI Session Analysis. الشاشة نفسها عربية فقط |
| الملف | `lib/screens/ai_analysis_screen.dart:30` |
| كيف تُفتح | أداة `ai_analysis`، مركز التقارير (`lib/screens/reports_center_screen.dart:225`)، سجل التشخيص (`lib/screens/vehicle_diagnostic_history_screen.dart:133`)، المساعد (`lib/screens/assistant_navigation.dart:210`، `lib/screens/assistant_navigation.dart:355`) |
| الوسيطان | `initialSelection` جلسات مختارة مسبقاً، `showResultsFirst` لفتح تبويب النتيجة |

| التبويب | الأقسام والأصناف | الإجراءات |
|---|---|---|
| «الجلسات (n)» `_buildSelectionTab` (`:598`) | أيقونة الفلاتر `_FilterButton` ← ورقة `_FilterSheet` (التاريخ والنظام والخطورة)، وخمس جلسات في كل صفحة `_Pager`، `_SelectionBar` (`:1085`)، `_SessionTile` (`:1129`)، `_CompareTable` (`:1266`)، `_PreviewCard` (`:1348`)، `_RunningCard` (`:1503`) | اختيار 2–20 جلسة `_toggle` (`:413`)؛ «معاينة ما سيُرسل» `_runPreview` (`:458`)؛ «إرسال للتحليل على الخادم» `_submit` (`:474`)؛ «تقرير مقارنة الجلسات» `_comparisonReport` (`:512`)؛ تفاصيل الجلسة `_SessionDetailsSheet` (`:1567`) مع حفظ ملاحظات `updateSessionNotes` |
| «النتيجة» `_buildResultTab` (`:834`) | `_AnalysisResultView` (`:1888`): ملخص، أعطال مترابطة `_RelatedGroup`، أسباب `_RootCauses`، متكررة، تدهور حساسات، أولويات `_PriorityRow`، فحوص، مخاطر، قيود. كل بطاقة عنوانها فقط ومحتواها خلف «عرض المزيد» (`_section`)، وإخلاء المسؤولية وملاحظة التطبيق أعلى الصفحة خلف زر واحد | «تقرير PDF للتحليل»، «استئناف متابعة التحليل» `resumeMultiAnalysis` (`:1937`)، `AskAssistantButton` |
| «السابقة» `_buildHistoryTab` (`:919`) | بطاقات آخر 10 نتائج محفوظة | `showCachedMultiAnalysis(item)` (`:948`) |

**الحالات:** بلا مركبة، هياكل تحميل، لا جلسات، لا مطابقات للمرشّحات، اختيار غير صالح، جارٍ، خدمة غير منشورة (محايدة، `:850`)، خطأ، نتيجة معلّقة/جزئية/فاشلة، قسم «لم يُرسل الخادم هذا القسم» مميّز عن قسم فارغ (`:1911`). «المحتمل» يُميَّز بخلفية أفتح وعنوان مائل (`_ItemBox.dashedLook`، `:2391`). ويحوي الملف أيضاً بناء أقسام PDF: `buildAiAnalysisReportSections` (`:2519`) و`buildMultiSessionComparisonSections` (`:2707`).

### الحركة والاتجاه والمفاتيح في الشاشات التي لم تُفصَّل أعلاه

| الشاشة | الحركة | الاتجاه RTL/LTR | ملاحظات المظهر |
|---|---|---|---|
| `HealthScreen` | `MotionEntrance` لأول ثلاث كتل، `ScoreRing`، `AnimatedProgressBar` | الردود الخام LTR (`lib/screens/health_screen.dart:1833`) | أغلب الألوان عبر `palette.readable`؛ نتيجة التحقق وحالة الكود ألوان خام (`lib/screens/health_screen.dart:1342`، `lib/screens/health_screen.dart:1568`) |
| `VehicleHealthRecordScreen` | `MotionSwitcher` بين الهيكل والمحتوى | RTL افتراضي | يعتمد `Theme.of(context)` لا `Palette` |
| `HistoryScreen` | ورقة التفاصيل بـ`AppMotion.sheetStyle` (`lib/screens/history_screen.dart:402`) | النتيجة والرد الخام LTR | أيقونة الفشل لون خام |
| `ReportsCenterScreen` | `MotionEntrance` لكل بطاقة، `MotionPress` 0.985 | RTL افتراضي | ألوان `palette` |
| `ReportPreviewPage` | `ScanPulse` أثناء التوليد | عارض PDF من الحزمة | — |
| `SyncStatusScreen` | هياكل التحميل فقط | `PositionedDirectional` لزر الإخفاء | ألوان خام للمرفوض |
| `SettingsScreen` | `AnimatedContainer` و`AnimatedSwitcher` لاختيار المظهر، `MotionExpandable` | سجل BLE مفروض LTR | ألوان `palette` |
| `AiAnalysisScreen` | `MotionEntrance` للجلسات، هياكل للتحميل الأول | البروتوكول والفيرموير LTR عبر `DiagInfoRow(ltr: true)` | `_CompareTable` يُمرَّر أفقياً |

<a id="s9"></a>

## 9. سجل مكوّنات الواجهة ونظام التصميم

استخدم الاسم التقني في هذا السجل عند طلب أي تعديل على شاشة أو بطاقة أو زر.

### مكوّنات الرئيسية والتشخيص والمراقبة

الأسماء التي تبدأ بشرطة سفلية خاصة بملفها. «—» تعني لا يوجد مفتاح ثابت.

| اسم المكوّن | الاسم المعروض | الموقع | النوع | يُستخدم في | ValueKey |
|---|---|---|---|---|---|
| `MainShell` | الهيكل الرئيسي | `lib/screens/main_shell.dart:70` | هيكل | `_BootShell` | `nav-icon-pop-<i>` |
| `HomeScreen` | الرئيسية | `lib/screens/home_screen.dart:42` | شاشة | تبويب 0 | — |
| `_DashboardHero` | بطاقة الترحيب | `lib/screens/home_screen.dart:1395` | بطاقة | الرئيسية | `home-connect-button` |
| `_HomeStatusIndicator` | زر شارة الاتصال | `lib/screens/home_screen.dart:1345` | زر | شريط الرئيسية | — |
| `_VehicleSelectionSheet` | اختيار مركبة | `lib/screens/home_screen.dart:354` | ورقة | الرئيسية | — |
| `_VehicleRegistrationForm` | إضافة مركبة | `lib/screens/home_screen.dart:518` | نموذج | ورقة الاختيار | `registration` وما يبدأ بـ `registration-` |
| `_VinDecodeCard` | ما استُنتج من رقم الهيكل | `lib/screens/home_screen.dart:1037` | بطاقة | نموذج الإضافة | `vin-decode-apply`، `vin-decode-online` |
| `_RegistrationSummary` | تأكيد معلومات المركبة | `lib/screens/home_screen.dart:1210` | ملخص | نموذج الإضافة | — |
| `HomeConnectionBadge` | شارة الاتصال | `lib/screens/home_widgets/home_connection.dart:113` | شارة | الرئيسية | — |
| `WelcomeCollapseSlot` | خانة بطاقة الترحيب | `lib/screens/home_widgets/home_connection.dart:181` | حركة | الرئيسية | — |
| `WelcomeFlightLayer` | طبقة طيران البطاقة | `lib/screens/home_widgets/home_connection.dart:273` | حركة | الرئيسية | — |
| `SmartWelcomeBackCard` | بطاقة العودة | `lib/screens/home_widgets/smart_welcome_back_card.dart:54` | بطاقة | الرئيسية | `smart-welcome-back-card` |
| `UpdateOdometerButton` | تحديث العداد | `lib/screens/home_widgets/smart_welcome_back_card.dart:326` | زر | بطاقة العودة | `welcome-back-odometer` |
| `UpdateVehicleDetailsButton` | بيانات السيارة | `lib/screens/home_widgets/smart_welcome_back_card.dart:366` | زر | بطاقة العودة | `welcome-back-vehicle` |
| `DismissWelcomeBackButton` | لاحقاً | `lib/screens/home_widgets/smart_welcome_back_card.dart:391` | زر | بطاقة العودة | `welcome-back-later` |
| `HomeVehicleCard` | بطاقة المركبة | `lib/screens/home_widgets/vehicle_card.dart:29` | بطاقة | الرئيسية | `no-vehicle`، `vehicle:<id>` |
| `VehicleHeroImage` | صورة المركبة البطل | `lib/screens/home_widgets/vehicle_card.dart:289` | صورة | بطاقة المركبة | `hero-switch-vehicle`، `hero-edit-image` |
| `VehicleHeroImageContainer` | حاوية الصورة المتجاوبة | `lib/screens/home_widgets/vehicle_card.dart:344` | تخطيط | بطاقة المركبة | — |
| `_OdometerTile` | عداد المسافة | `lib/screens/home_widgets/vehicle_card.dart:719` | خانة | بطاقة المركبة | — |
| `_VinTile` | رقم الهيكل | `lib/screens/home_widgets/vehicle_card.dart:838` | خانة | بطاقة المركبة | — |
| `_SpecTile` | خانة معلومة | `lib/screens/home_widgets/vehicle_card.dart:623` | خانة | بطاقة المركبة | `vehicle-specs-tile` |
| `VehicleOverviewCarousel` | دوّار نظرة المركبة | `lib/screens/home_widgets/vehicle_overview_carousel.dart:111` | دوّار | الرئيسية | `carousel-page-*` |
| `VehicleOverviewPageIndicator` | مؤشر الصفحات | `lib/screens/home_widgets/vehicle_overview_carousel.dart:342` | مؤشر | الدوّار | `carousel-indicator-<i>` |
| `FavoriteLiveGaugesPage` | المقاييس المفضلة | `lib/screens/home_widgets/vehicle_overview_carousel.dart:405` | صفحة دوّار | الدوّار | `favorite-gauge:<key>` |
| `FavoriteGaugesEmptyState` | لا مقاييس مفضلة بعد | `lib/screens/home_widgets/vehicle_overview_carousel.dart:507` | حالة فارغة | الدوّار | — |
| `OpenLiveDataButton` | البيانات الحية | `lib/screens/home_widgets/vehicle_overview_carousel.dart:553` | زر | الدوّار | `open-live-data-button` |
| `VehicleHealthStatusPage` | حالة المركبة | `lib/screens/home_widgets/vehicle_overview_carousel.dart:613` | صفحة دوّار | الدوّار | `carousel-page-health` |
| `MaintenanceOverviewPage` | الصيانة | `lib/screens/home_widgets/vehicle_overview_carousel.dart:626` | صفحة دوّار | الدوّار | `carousel-page-maintenance` |
| `OverdueMaintenanceSummary` | تحتاج إجراءً | `lib/screens/home_widgets/vehicle_overview_carousel.dart:828` | عدّاد | صفحة الصيانة | — |
| `UpcomingMaintenanceSummary` | تقترب | `lib/screens/home_widgets/vehicle_overview_carousel.dart:840` | عدّاد | صفحة الصيانة | — |
| `HealthyMaintenanceSummary` | ضمن الموعد | `lib/screens/home_widgets/vehicle_overview_carousel.dart:852` | عدّاد | صفحة الصيانة | — |
| `MaintenanceItemCard` | بند صيانة | `lib/screens/home_widgets/vehicle_overview_carousel.dart:865` | بطاقة | صفحة الصيانة | `maintenance-item:<id>` |
| `ViewMoreMaintenanceButton` | عرض المزيد | `lib/screens/home_widgets/vehicle_overview_carousel.dart:972` | زر | صفحة الصيانة | `view-more-maintenance-button` |
| `VehicleOverviewCard` | حالة المركبة | `lib/screens/home_widgets/vehicle_overview.dart:35` | بطاقة | الدوّار | — |
| `_OverviewStat` | سطر ملخص | `lib/screens/home_widgets/vehicle_overview.dart:178` | سطر تفاعلي | `VehicleOverviewCard` | — |
| `AppToolEntry` | تعريف أداة | `lib/screens/home_widgets/vehicle_overview.dart:264` | بيانات | الأدوات والرئيسية | — |
| `ToolsHub` | شبكة كل الأدوات | `lib/screens/home_widgets/vehicle_overview.dart:434` | شبكة | تبويب الأدوات | `tool-grid-item:<id>` |
| `HomeNotificationBell` | جرس التنبيهات | `lib/screens/home_widgets/vehicle_overview.dart:600` | زر | شريط الرئيسية | — |
| `HomeQuickToolsSection` | أدوات الرئيسية | `lib/screens/home_widgets/home_quick_tools.dart:32` | قسم | الرئيسية | — |
| `ComprehensiveScanToolCard` | الفحص الشامل | `lib/screens/home_widgets/home_quick_tools.dart:76` | بطاقة | الرئيسية | `quick-tool:comprehensive_scan` |
| `MaintenanceCenterToolCard` | مركز الصيانة | `lib/screens/home_widgets/home_quick_tools.dart:84` | بطاقة | الرئيسية | `quick-tool:maintenance_center` |
| `TripsToolCard` | الرحلات | `lib/screens/home_widgets/home_quick_tools.dart:92` | بطاقة | الرئيسية | `quick-tool:trips` |
| `QuickToolCard` | بطاقة أداة مميزة | `lib/screens/home_widgets/home_quick_tools.dart:101` | بطاقة | الثلاث أعلاه | `quick-tool:<id>` |
| `ViewAllToolsButton` | عرض المزيد | `lib/screens/home_widgets/home_quick_tools.dart:183` | زر | الرئيسية | `view-all-tools-button` |
| `QuickAIConversationBar` | اسأل عن سيارتك... | `lib/screens/home_widgets/quick_ai_bar.dart:88` | شريط ثابت | الرئيسية | `quick-ai-conversation-bar` |
| `QuickAIConversationIcon` | أيقونة الذكاء | `lib/screens/home_widgets/quick_ai_bar.dart:159` | أيقونة | الشريط | — |
| `QuickAIConversationInput` | النص الإرشادي | `lib/screens/home_widgets/quick_ai_bar.dart:180` | نص | الشريط | — |
| `QuickAIConversationButton` | بدء المحادثة | `lib/screens/home_widgets/quick_ai_bar.dart:202` | زر | الشريط | `quick-ai-conversation-button` |
| `HeaderHistoryButton` | السجل | `lib/screens/home_widgets/quick_ai_bar.dart:242` | زر | شريط الرئيسية | `header-history-button` |
| `_VehicleSpecsEditorSheet` | مواصفات المركبة | `lib/screens/home_widgets/vehicle_specs_editor.dart:29` | ورقة | بطاقة المركبة، بطاقة العودة | `vehicle-specs-save` |
| `AllToolsScreen` | الأدوات | `lib/screens/all_tools_screen.dart:11` | شاشة | تبويب 1 | — |
| `LiveDataScreen` | البيانات الحية | `lib/screens/live_data_screen.dart:36` | شاشة | الأدوات، الدوّار، التنبيهات، المساعد | `page-info:liveData` |
| `FavoriteSensorGaugeCard` | بطاقة مقياس مفضّل | `lib/screens/live_data_screen.dart:1375` | بطاقة | الدوّار | — |
| `SensorStatusChip` | حالة الحساس | `lib/screens/live_data_screen.dart:2487` | شريحة | البيانات الحية | — |
| `_SensorTile` | بطاقة حساس | `lib/screens/live_data_screen.dart:1547` | بطاقة | البيانات الحية | — |
| `_LiveValueSheet` | تفاصيل الحساس | `lib/screens/live_data_screen.dart:1688` | ورقة | البيانات الحية | — |
| `_RecordingCard` | تسجيل محفوظ | `lib/screens/live_data_screen.dart:2347` | بطاقة قابلة للطي | البيانات الحية | — |
| `LiveGauge` | المقياس الدائري | `lib/widgets/live_gauge.dart:14` | مقياس | البيانات الحية، الدوّار | — |
| `LiveLineChart` | مخطط القراءة | `lib/widgets/live_gauge.dart:289` | مخطط | ورقة الحساس | — |
| `FaultsScreen` | أعطال السيارة | `lib/screens/faults_screen.dart:45` | شاشة | الأدوات | `fault-<id>` |
| `DiagnosticFaultCard` | بطاقة العطل | `lib/widgets/diagnostic_fault_card.dart:112` | بطاقة | الأعطال، الفحص، التفاصيل، السجل | — |
| `RelatedFaultsSummary` | قد تكون أعطالاً مرتبطة | `lib/widgets/diagnostic_fault_card.dart:468` | بطاقة | الأعطال | — |
| `FaultDetailsExpandButton` | تفاصيل تقنية | `lib/widgets/diagnostic_fault_card.dart:553` | قسم مطوي | بطاقة العطل | — |
| `FaultDetailsScreen` | تفاصيل العطل | `lib/screens/fault_details_screen.dart:30` | شاشة | الأعطال، الفحص، التنبيهات، المساعد، التحليل الذكي | — |
| `DiagnosticScannerScreen` | الفحص الشامل | `lib/screens/diagnostic_scanner_screen.dart:32` | شاشة | الأدوات، الرئيسية، الأنظمة، التنبيهات، المساعد | `dtc-<code>` |
| `_ScanControlCard` | فحص شامل للقراءة فقط | `lib/screens/diagnostic_scanner_screen.dart:429` | بطاقة إجراء | الفحص الشامل | — |
| `_SummaryMetrics` | مؤشرات العدّ | `lib/screens/diagnostic_scanner_screen.dart:716` | مؤشرات | الفحص الشامل | — |
| `_ClearCodesCard` | مسح أكواد الأعطال | `lib/screens/diagnostic_scanner_screen.dart:2019` | بطاقة إجراء | الفحص الشامل | — |
| `VehicleSystemsScreen` | أنظمة المركبة | `lib/screens/vehicle_systems_screen.dart:16` | شاشة | الأدوات، الفحص الشامل | `page-info:vehicleSystems` |
| `VehicleSystemsList` | حالة الأنظمة | `lib/screens/vehicle_systems_screen.dart:181` | قائمة | الأنظمة، الفحص الشامل | `system-<name>`، `system-state-<name>` |
| `VehicleDiagnosticHistoryScreen` | سجل تشخيص المركبة | `lib/screens/vehicle_diagnostic_history_screen.dart:24` | شاشة | بطاقة المركبة، سجل الصحة | معرّف الجلسة |
| `DiagnosticRecordDetailsScreen` | تفاصيل التقرير التشخيصي | `lib/screens/vehicle_diagnostic_history_screen.dart:249` | شاشة | السجل، المساعد | — |
| `DeviceManagementScreen` | إدارة الجهاز | `lib/screens/device_management_screen.dart:20` | شاشة | الرئيسية، الأدوات، الفحص، التنبيهات | `device-<id>` |
| `VehicleConnectionCard` | الاتصال بالمركبة وكشف البروتوكول | `lib/screens/vehicle_connection_card.dart:18` | بطاقة | إدارة الجهاز | `proto-<current>-<count>` |
| `NotificationsScreen` | التنبيهات | `lib/screens/notifications_screen.dart:85` | شاشة | الجرس، الأدوات، الملخص، إشعار النظام | `notification-<id>`، `page-info:notifications` |
| `MonitoringStatusStrip` | حالة المراقبة | `lib/screens/notifications_screen.dart:458` | شريط | التنبيهات، البيانات الحية، إعدادات المراقبة | — |
| `NotificationBellButton` | زر الجرس | `lib/screens/notifications_screen.dart:1612` | زر | `HomeNotificationBell` | — |
| `MonitoringSettingsScreen` | المراقبة والتنبيهات | `lib/screens/monitoring_settings_screen.dart:21` | شاشة | الإعدادات، التنبيهات، البيانات الحية، الملخص | `page-info:monitoring` |
| `_ThresholdsEditor` | حدود التنبيه لمركبتك | `lib/screens/monitoring_settings_screen.dart:388` | نموذج | إعدادات المراقبة | مفتاح المركبة |
| `VehicleSpecForm` | خطوات المواصفات 1–7 | `lib/widgets/vehicle_spec_form.dart:667` | نموذج | إضافة مركبة، محرر المواصفات | `spec-*`، `engine-*` |
| `VehicleStep` | خطوة مرقّمة | `lib/widgets/vehicle_spec_form.dart:600` | تخطيط | إضافة مركبة | — |
| `VehiclePickerField` | حقل اختيار | `lib/widgets/vehicle_picker.dart:20` | حقل | نموذج المواصفات | يمرّره المستدعي |
| `VehicleYearPickerField` | حقل السنة | `lib/widgets/vehicle_picker.dart:107` | حقل | نموذج المواصفات | `spec-year` |
| `PickerBadge` | شارة المصدر | `lib/widgets/vehicle_picker.dart:304` | شارة | المنتقي، بطاقة VIN | — |
| `VehicleImageCard` | صورة المركبة | `lib/widgets/vehicle_image_card.dart:17` | صورة | بطاقة المركبة، شاشة المساعد | — |
| `VehicleBrandLogo` | شعار الشركة | `lib/widgets/vehicle_brand_logo.dart:15` | صورة | بطاقة المركبة، المنتقي، ملخص التسجيل | `logo:<make>`، `fallback` |
| `VehicleImageCropScreen` | قص صورة المركبة | `lib/screens/vehicle_image_editor.dart:178` | شاشة | ورقة الصورة | — |

### المكوّنات المشتركة ومكوّنات بقية الشاشات

«مشترك» = عام يُعاد استعماله بين الشاشات. «خاص» = صنف يبدأ بـ`_` داخل ملفه. «—» = لا مفتاح. عمود «يُستخدم في» مأخوذ من بحث نصي عن الاستدعاءات.

#### مكوّنات مشتركة: `lib/widgets/common.dart`

| المكوّن | الاسم المعروض / الوظيفة | المرجع | النوع | يُستخدم في | ValueKey |
|---|---|---|---|---|---|
| `SectionHeader` | ترويسة قسم: أيقونة وعنوان ووصف وإجراء | `lib/widgets/common.dart:19` | مشترك | 17 ملفاً، منها كل شاشات هذا الجزء عدا السجل والمعاينة والمساعد وسجل صحة الخادم | — |
| `StatusPill` | شريحة حالة الاتصال | `lib/widgets/common.dart:92` | مشترك | الإعدادات، الفحص، إدارة الجهاز، البيانات الحية، شارة الرئيسية | `<status>\|<label>` داخلي |
| `FriendlyError` | تحويل النص التقني إلى رسالة مفهومة (`from`) | `lib/widgets/common.dart:214` | أداة | `ErrorBanner`، المعاينة، الصحة، السجل، المزامنة، المساعد | — |
| `ErrorBanner` | لافتة خطأ مع «التفاصيل التقنية» و«إعادة المحاولة» | `lib/widgets/common.dart:290` | مشترك، `StatefulWidget` | 15 شاشة/ودجت | — |
| `EmptyState`، `EmptyState.kind(StateKind)` | حالة فراغ/خطأ/عدم توفر، 10 أنواع جاهزة | `lib/widgets/common.dart:443`، `lib/widgets/common.dart:460` | مشترك | معظم الشاشات | — |
| `MetricTile` | مربع قراءة (أيقونة، قيمة، تسمية). يحوي `Expanded` فيلزم وضعه داخل `Row` | `lib/widgets/common.dart:600` | مشترك | الرحلات، خط الأساس، الفحص | القيمة نفسها، داخلي |
| `AdaptiveTileGrid` | شبكة بعدد أعمدة حسب العرض | `lib/widgets/common.dart:673` | مشترك | `_SummaryStrip`، `ToolsHub` | — |
| `ActionTile` | بلاطة أداة، تعرض سبب التعطيل | `lib/widgets/common.dart:715` | مشترك | `ToolsHub` | `tool-grid-item:<id>` من المستدعي |
| `DtcCodeBadge` | شارة كود LTR، الضغط ينسخ | `lib/widgets/common.dart:833` | مشترك | الرحلات، الصحة، الفحص، الأنظمة، المساعد، التحليل | — |
| `confirmAction`، `confirmDisconnect` | حوار تأكيد موحّد | `lib/widgets/common.dart:909`، `lib/widgets/common.dart:952` | دالة | السجل، الإعدادات، الصحة، الفحص، بطاقة الاتصال، إدارة الجهاز | — |
| `showFeedback` | رسالة نتيجة بنبرة واهتزاز | `lib/widgets/common.dart:963` | دالة | الرحلات، السجل، الصحة، الفحص، بطاقة المركبة | — |
| `showResultSheet` | ورقة نتيجة أمر/فحص | `lib/widgets/common.dart:1007` | دالة | الإعدادات، الأعطال، الفحص | — |
| `formatRecordTime` | تنسيق التاريخ والساعة | `lib/widgets/common.dart:1168` | دالة | معظم الشاشات | — |

#### مكوّنات الحركة: `lib/widgets/app_motion.dart`

| المكوّن | الوظيفة | المرجع | يُستخدم في (ضمن النطاق) | عند تقليل الحركة |
|---|---|---|---|---|
| `MotionSettings`، `AppHaptics` | تمرير تفضيل الاهتزاز وتنفيذه | `lib/widgets/app_motion.dart:71`، `lib/widgets/app_motion.dart:91` | كل التطبيق | الاهتزاز مستقل عن تقليل الحركة |
| `MotionPress` | تصغير 0.97 أثناء الضغط | `lib/widgets/app_motion.dart:116` | بطاقات الرحلات والتقارير والإعدادات وأزرار الخريطة والإرسال | لا تصغير |
| `MotionEntrance` | تلاشٍ وصعود 8 بكسل مرة واحدة، مدة 550 ms | `lib/widgets/app_motion.dart:149` | معظم الشاشات | فوري |
| `MotionSwitcher` | تبديل محتوى | `lib/widgets/app_motion.dart:175` | سجل صحة الخادم | مدة صفر |
| `MotionSkeleton`، `SkeletonList` | هياكل تحميل (دورة 1400 ms) | `lib/widgets/app_motion.dart:221`، `lib/widgets/app_motion.dart:295` | الصحة، الصيانة، السجل، المزامنة، التحليل، المساعد | ثابت |
| `AnimatedNumber` | عدّاد بين قيمتين حقيقيتين | `lib/widgets/app_motion.dart:342` | ملخص الصيانة، درجة الخادم | القيمة مباشرة |
| `AnimatedProgressBar` | شريط تقدّم؛ `null` = مسار فارغ | `lib/widgets/app_motion.dart:399` | الصحة، الصيانة، خط الأساس | مباشر |
| `ScoreRing` | حلقة 0–100، مدة 900 ms | `lib/widgets/app_motion.dart:462` | الصحة، الرئيسية | مباشر |
| `PulseDot` | نقطة حالة تنبض عند النشاط فقط | `lib/widgets/app_motion.dart:606` | `StatusPill` | ساكنة |
| `ScanPulse` | موجات عملية بلا نسبة | `lib/widgets/app_motion.dart:702` | معاينة التقرير، الفحص، إدارة الجهاز | أيقونة ودائرة انتظار |
| `SuccessCheck` | علامة نجاح | `lib/widgets/app_motion.dart:839` | `showResultSheet` | ساكنة |
| `MotionExpandable` | قسم قابل للطي | `lib/widgets/app_motion.dart:876` | الإعدادات، ردود المساعد، بطاقة العطل، تفاصيل العطل | فوري |
| `AppPageTransitions` | انتقال الشاشات على Android وWindows وLinux | `lib/widgets/app_motion.dart:1002` | `AppTheme` | بلا انتقال |

لا مفاتيح ثابتة في هذا الملف.

#### بقية المكوّنات المشتركة

| المكوّن | الاسم المعروض | المرجع | النوع | يُستخدم في | ValueKey |
|---|---|---|---|---|---|
| `PageInformationButton` | معلومات الصفحة / About this page | `lib/widgets/page_information.dart:358` | مشترك | 11 صفحة في `PageInfo` | `page-info:<page>` |
| `PageInformationSheet`، `showPageInformation` | الورقة نفسها | `lib/widgets/page_information.dart:400`، `lib/widgets/page_information.dart:376` | مشترك | الزر أعلاه، قائمتا الصيانة والصحة | — |
| `PageOperationPolicyContent` | محتوى الصفحات عربي/إنجليزي | `lib/widgets/page_information.dart:36` | بيانات | الورقة | — |
| `SensorSparkline` | رسم مصغّر مع خط متوسط واحد | `lib/widgets/health_chart.dart:9` | مشترك | الصحة، خط الأساس، درجة الخادم، المساعد، البيانات الحية | — |
| `OdometerSyncStatusIndicator` | حالة مزامنة العداد | `lib/widgets/odometer_sync_widgets.dart:109` | مشترك | الصيانة، بطاقة المركبة | — |
| `OdometerUpdateHistory`، `showOdometerUpdateHistory` | سجل تحديثات العداد / Odometer update history | `lib/widgets/odometer_sync_widgets.dart:175`، `lib/widgets/odometer_sync_widgets.dart:159` | مشترك | الصيانة | `odometer-conflict-keep` |
| `RemoteHealthScoreCard` | درجة الخادم | `lib/widgets/remote_health_score_card.dart:20` | بطاقة | الصحة | — |
| `AssistantStrings` | نصوص المساعد عربي/إنجليزي | `lib/widgets/assistant_components.dart:25` | أداة | كل واجهات المساعد، الصيانة، التنبيهات | — |
| `AssistantMetaChips` | الخطورة، الثقة، كفاية الأدلة، عمر البيانات | `lib/widgets/assistant_components.dart:425` | مشترك | فقاعة الرد | — |
| `AssistantSectionView` | قسم رد مصنّف | `lib/widgets/assistant_components.dart:475` | مشترك | فقاعة الرد | — |
| `AssistantSourceTile` | مصدر قابل للفتح أو سبب المنع | `lib/widgets/assistant_components.dart:525` | مشترك | `_SourcesBlock` | — |
| `AssistantDtcCardView` | بطاقة عطل | `lib/widgets/assistant_components.dart:612` | بطاقة | فقاعة الرد | — |
| `AssistantSensorCardView` | بطاقة حساس | `lib/widgets/assistant_components.dart:702` | بطاقة | فقاعة الرد | — |
| `AssistantMaintenanceText`، `AssistantMaintenanceCardView` | نص وبطاقة صيانة | `lib/widgets/assistant_components.dart:786`، `lib/widgets/assistant_components.dart:894` | أداة، بطاقة | فقاعة الرد | — |
| `AssistantChartView` | رسم من الخادم | `lib/widgets/assistant_components.dart:954` | بطاقة | فقاعة الرد | — |
| `AssistantHealthSummaryView` | ملخص صحة | `lib/widgets/assistant_components.dart:990` | بطاقة | فقاعة الرد | — |
| `AssistantSendButton` | إرسال / Send (جاهز، جارٍ الإرسال، إيقاف، إلغاء) | `lib/widgets/assistant_components.dart:1033` | زر | `_Composer` | `assistant-send-button` |
| `AssistantAttachmentChip` | مرفق قابل للإزالة | `lib/widgets/assistant_components.dart:1146` | شريحة | `_Composer` | — |
| `AssistantMarkdown`، `assistantPlainText` | عارض Markdown بلا حزمة؛ لا روابط قابلة للفتح ولا HTML ولا تحميل صور | `lib/widgets/assistant_markdown.dart:17`، `lib/widgets/assistant_markdown.dart:422` | مشترك، دالة | الرد، الأقسام، تصدير PDF | — |
| `AIAssistantResponseRenderer` | الخلاصة ثم «إظهار المزيد» و«التفاصيل والأدلة» | `lib/widgets/ai_assistant_response_renderer.dart:20` | مشترك | `_AssistantBubble` | `ai-more-<id>-<severity>`، `ai-details-<id>-<severity>` |
| `AskAssistantButton` | اسأل AI / Ask AI | `lib/screens/vehicle_assistant_screen.dart:57` | زر | 10 ملفات شاشات | — |
| `DiagCard`، `DiagInfoRow`، `DiagTag`، `DiagNotice`، `SeverityTag` | عناصر الفحص المشتركة (توثيقها التفصيلي مع شاشات الفحص) | `lib/screens/diagnostic_common.dart:18`، `lib/screens/diagnostic_common.dart:129`، `lib/screens/diagnostic_common.dart:225`، `lib/screens/diagnostic_common.dart:281`، `lib/screens/diagnostic_common.dart:410` | مشترك | الصحة، التقارير، المزامنة، التحليل، المساعد | — |

#### مكوّنات الرحلات والصيانة ذات المفاتيح

| المكوّن | الاسم المعروض | المرجع | النوع | يُستخدم في | ValueKey |
|---|---|---|---|---|---|
| `ViewTripRouteButton` | عرض المسار / View Route | `lib/screens/trip_details_cards.dart:110` | زر | `TripRouteSection` | `view-trip-route` |
| `TripRoutesDeleteButton` | حذف كل المسارات | `lib/screens/trip_details_cards.dart:436` | زر | `TripsScreen` | `trip-route-delete-all` |
| `TripRouteMap` | رسم المسار | `lib/screens/trip_route_screen.dart:321` | خريطة | `TripRouteScreen` | `trip-route-map`، `trip-route-paint` |
| `FitTripRouteButton` | عرض المسار كاملاً / Fit route | `lib/screens/trip_route_screen.dart:518` | زر | `TripRouteMap` | `fit-trip-route` |
| `TripStreetToggle` | إظهار/إخفاء الشوارع / Show, Hide streets | `lib/screens/trip_route_screen.dart:545` | زر | `TripRouteMap` | `trip-street-toggle` |
| `TripStreetLayer` | خريطة الشوارع | `lib/screens/trip_street_layer.dart:68` | طبقة | `TripRouteMap` | معرّف المربع `(z,x,y)` |
| `TripRouteProjection` | إسقاط مركاتور (ليس ودجت) | `lib/screens/trip_route_screen.dart:255` | منطق عرض | الخريطة وطبقة الشوارع | — |
| `_ReportTile` | بطاقة تقرير | `lib/screens/reports_center_screen.dart:498` | خاص | `ReportsCenterScreen` | `report-action-<type>` |
| `_OdometerSyncRow` | حالة مزامنة العداد | `lib/screens/maintenance_center_screen.dart:1102` | خاص | `_OdometerCard` | `odometer-history` |
| `_OdometerDialog` | تحديث العداد | `lib/screens/maintenance_center_screen.dart:2183` | حوار | الصيانة | `odometer-read-from-vehicle` |
| `_OdometerDecreaseDialog` | إنقاص قراءة العداد؟ | `lib/screens/maintenance_center_screen.dart:2066` | حوار | الصيانة | `odometer-decrease-other`، `odometer-decrease-confirm` |

الأصناف الخاصة الأخرى مذكورة بأسطرها داخل أقسام الشاشات أعلاه، ولا مفاتيح لها. الشاشات التالية بلا مفاتيح إجراءات يمكن الإشارة إليها في الاختبارات: `HealthScreen`، `BaselineScreen`، `SyncStatusScreen`، `HistoryScreen`، `AiAnalysisScreen`، `VehicleHealthRecordScreen`، و`SettingsScreen` (فيها مفتاح داخلي لأيقونة الاختيار فقط).

### نظام التصميم كما هو في الكود

المصدر: `lib/theme/app_colors.dart` (الألوان)، `lib/theme/app_tokens.dart` (الرموز، ويُصدَّر من ملف الألوان)، `lib/theme/app_theme.dart` (`AppTheme.light()` و`AppTheme.dark()`، Material 3)، `lib/widgets/app_motion.dart` (الحركة).

#### الألوان المحايدة — `Palette`

| الرمز | فاتح | داكن | المرجع |
|---|---|---|---|
| `background` | `#F5F5F5` | `#0D1117` | `lib/theme/app_colors.dart:26`، `lib/theme/app_colors.dart:34` |
| `card` | `#FFFFFF` | `#161B22` | `lib/theme/app_colors.dart:27`، `lib/theme/app_colors.dart:35` |
| `surface` | `#EEEEEE` | `#222831` | `lib/theme/app_colors.dart:30`، `lib/theme/app_colors.dart:38` |
| `border` | `#E0E2E5` | `#30363D` | `lib/theme/app_colors.dart:29`، `lib/theme/app_colors.dart:37` |
| `text` | `#222831` | `#EEEEEE` | `lib/theme/app_colors.dart:28`، `lib/theme/app_colors.dart:36` |
| `textMuted` | `#626975` | `#9CA3AF` | `lib/theme/app_colors.dart:31`، `lib/theme/app_colors.dart:39` |
| `onPrimary` (لون العناصر الأساسية فوق الخلفية) | `#222831` | `#9CA3AF` (مطابق لـ`textMuted` الداكن) | `lib/theme/app_colors.dart:273`، `lib/theme/app_colors.dart:290` |
| `disabled` | `textMuted` بشفافية 55٪ | كذلك | `lib/theme/app_colors.dart:256` |

`primary` = `#222831` و`secondary` = `#9CA3AF`. الأسماء القديمة `olive` و`oliveDark` و`oliveLight` أسماء بديلة لها (`lib/theme/app_colors.dart:21`). في `ColorScheme`: `primary` فاتح `#222831` وداكن `#9CA3AF`.

#### الألوان الدلالية و`StatusTone`

| المعنى | فاتح | داكن | النبرة والأيقونة |
|---|---|---|---|
| نجاح/سليم | `#3A7D5C` | `#7CC9A0` | `healthy`، `check_circle_rounded` |
| تحذير | `#9A6414` | `#E8B464` | `warning`، `warning_amber_rounded` |
| خطأ/حرج | `#B84A4A` | `#F08A8A` | `critical`، `error_rounded` |
| معلومة | `#2F6F9F` | `#8CC4EC` | `info`، `info_rounded` |
| صيانة | `#6B5CA5` | `#B9ADEB` | `maintenance`، `build_circle_rounded` |
| إبراز ثانوي `accent` | `#7A5A00` | `#FFD369` | — |
| غير متاح | `textMuted` | `textMuted` | `neutral`، `remove_circle_outline_rounded` |

`AppColors.error` وأخواتها ثابتة على القيمة الفاتحة. النسخة الصحيحة للوضع الحالي تأتي من `palette.error` أو `palette.readable(color)` (`lib/theme/app_colors.dart:61`). `palette.tint(color)`: 10٪ فاتح و14٪ داكن (`lib/theme/app_colors.dart:259`).

#### لون الإبراز — `AppAccentColor`

| الرمز | فاتح | داكن | الاستعمال |
|---|---|---|---|
| `accentColor` / `base` | `#FFD369` | `#FFD369` | الأزرار المعبّأة، FAB |
| `onAccentColor` | `#222831` | `#222831` | النص فوقه |
| `accentPressedColor` | `#F5C451` | `#F5C451` | الضغط (`ElevatedButton`) |
| `accentContainerColor` | `#FFF4D6` | `#3D3522` | مؤشر التنقل والمختار |
| `accentForegroundColor` | `#7A5A00` | `#FFD369` | نص/أيقونة إبراز |
| `accentControlColor` / `onAccentControlColor` | `#7A5A00` / أبيض | `#FFD369` / `#222831` | المفاتيح ومربعات الاختيار |
| `accentBorderColor` | `#7A5A00` 60٪ | `#FFD369` 60٪ | الحدود |
| `accentDisabledColor` / `onAccentDisabledColor` | `#EEEEEE` / `#626975` | `#222831` / `#9CA3AF` | المعطّل |

المرجع: `lib/theme/app_colors.dart:88`–`157`.

#### الطباعة

الخط الأساسي `Inter` مع بديل `Tajawal` للعربية (`lib/theme/app_theme.dart:125`). ارتفاع السطر العربي 1.45، وسقف التكبير 1.6 (`lib/theme/app_tokens.dart:90`).

| `AppFontSize` | بكسل | في `TextTheme` |
|---|---|---|
| `tick` | 10 | — (محاور الرسوم) |
| `micro` | 11 | `labelSmall` |
| `caption` | 12 | `bodySmall`، `labelMedium` |
| `bodySmall` | 13 | — |
| `body` | 14 | `bodyMedium`، `titleSmall`، `labelLarge` |
| `title` | 16 | `titleMedium`، `bodyLarge` |
| `titleLarge` | 18 | `titleLarge`، `headlineSmall`، شريط العنوان |
| `headline` | 20 | `headlineMedium` |
| `display` | 24 | `displaySmall`، `headlineLarge` |
| `displayLarge` | 28 | `displayMedium` |
| `hero` | 34 | `displayLarge` |

الأوزان: 400 للنص، 600 للتسميات، 700 للعناوين، 800 للعناوين البارزة، 900 للرقم البطل. الملفان المضمّنان من Tajawal هما Regular وBold فقط. `AssistantMarkdown` يستعمل 13.5 خارج السلّم (`lib/widgets/assistant_markdown.dart:18`).

#### المسافات والزوايا والمقاسات والتجاوب

| المجموعة | القيم | المرجع |
|---|---|---|
| `AppSpace` | xxs 2، xs 4، sm 8، md 12، lg 16، xl 20، xxl 24، xxxl 32، huge 48، screen 16 | `lib/theme/app_tokens.dart:15` |
| `kScreenPadding` | 16 يمين ويسار، 8 أعلى، 24 أسفل | `lib/widgets/common.dart:12` |
| `AppRadius` | xs 4، sm 8، md 12، lg 16، xl 20، xxl 24 (أعلى الأوراق)، pill 100 | `lib/theme/app_tokens.dart:31` |
| أسماء قديمة | `kRadius` = 16، `kRadiusSmall` = 12 | `lib/widgets/common.dart:10` |
| `AppSizes` | لمس 48، أيقونات 14/16/20/24، مربع أيقونة 38 | `lib/theme/app_tokens.dart:97` |
| `AppElevation` | `level1`: 6٪ وضبابية 12 وإزاحة 4، بلا ظل في الداكن. `level2`: فاتح 10٪/24/10، داكن 28٪/20/8 | `lib/theme/app_tokens.dart:110` |
| `AppBreakpoints` | medium 600، expanded 840 (شريط جانبي)، أقصى عرض للتطبيق 1100، عمود المحتوى 760 | `lib/theme/app_tokens.dart:141` |

المكوّنات المضبوطة في `AppTheme`: البطاقات (زاوية 16، حد، ارتفاع 1 فاتح و0 داكن)، الحقول، `Elevated`/`Filled`/`Outlined`/`Text`/`Icon`/`Segmented`، FAB، المفاتيح، مربعات الاختيار، الراديو، المنزلق، شريطا التنقل، التبويبات، الشرائح، الشارات، التلميحات، `SnackBar` عائمة، الحوارات (زاوية 20)، الأوراق السفلية (زاوية 24 مع مقبض)، القوائم، `ExpansionTile`، مؤشرات التقدّم، `ListTile`.

#### رموز الحركة — `AppMotion`

| الرمز | القيمة | | المنحنى | القيمة |
|---|---|---|---|---|
| `instant` | 90 ms (غير مستعمل) | | `standard` | `easeOutCubic` |
| `quick` | 150 ms | | `emphasized` | `easeInOutCubicEmphasized` |
| `short` | 200 ms | | `exit` | `easeInCubic` |
| `card` | 260 ms | | `spring` | `easeOutBack` |
| `page` | 300 ms | | `move` | `easeInOutCubic` |
| `value` | 320 ms | | | |
| `emphasis` | 420 ms | | `sheetStyle` | دخول 340 ms، خروج 220 ms |
| `progress` | 700 ms | | | |
| `ambient` | 1600 ms | | | |

المرجع: `lib/widgets/app_motion.dart:14`–`62`. مدد مكتوبة خارج الرموز: `MotionEntrance` 550 ms، الهيكل 1400 ms، الدرجات 900 ms (في الملف نفسه و`lib/widgets/remote_health_score_card.dart:212`).

**تقليل الحركة:** `AppMotion.reduced(context)` و`AppMotion.duration(context, d)` يقرآن `MediaQuery.disableAnimationsOf`. الحلقات المتكررة (`PulseDot`، `ScanPulse`، `MotionSkeleton`) تتوقف أيضاً عند إخفاء التبويب عبر `TickerMode`. الاستثناءات موثّقة في جدول المشاكل (الأوراق السفلية وانتقالات iOS).

### اللغة والاتجاه عبر التطبيق

لا يوجد نظام ترجمة (لا `l10n` ولا ملفات `.arb`). لكل ملف يدعم الإنجليزية صنف نصوص خاص (`_Strings` أو `AssistantStrings`) يختار حسب `Localizations.maybeLocaleOf(context)?.languageCode == 'en'`. ولأن اللغة مثبّتة على `ar` (`lib/main.dart:64`) فالمسار الإنجليزي لا يعمل إلا في الاختبارات. القياس: عدد أسطر النصوص العربية في الملف، وهل يقرأ لغة الواجهة.

| الفئة | الملفات (عدد أسطر النصوص العربية التقريبي) |
|---|---|
| تتبع لغة الواجهة كلياً أو أغلبها | `assistant_components.dart` (170)، `page_information.dart` (95)، `vehicle_assistant_screen.dart`، `assistant_navigation.dart`، `odometer_sync_widgets.dart` (24)، `trip_route_screen.dart` (21)، `vehicle_spec_form.dart`، `diagnostic_fault_card.dart`، `all_tools_screen.dart`، `main_shell.dart`، وودجات الرئيسية (`vehicle_card`، `vehicle_overview`، `vehicle_overview_carousel`، `home_connection`، `home_quick_tools`، `quick_ai_bar`، `smart_welcome_back_card`، `vehicle_specs_editor`)، `vehicle_image_card.dart` |
| جزئية | `trip_details_cards.dart`: زر «عرض المسار» وحده (`lib/screens/trip_details_cards.dart:117`)؛ `maintenance_center_screen.dart`: `maintenanceRemainingText` وحدها؛ `vehicle_diagnostic_history_screen.dart`: اختيار نص التحليل فقط |
| عربية فقط | `ai_analysis_screen.dart` (316)، `diagnostic_scanner_screen.dart` (251)، `maintenance_center_screen.dart` (195)، `live_data_screen.dart` (181)، `health_screen.dart` (137)، `device_management_screen.dart` (118)، `baseline_screen.dart` (106)، `trips_screen.dart` (103)، `vehicle_connection_card.dart` (85)، `faults_screen.dart` (84)، `monitoring_settings_screen.dart` (75)، `home_screen.dart` (73)، `notifications_screen.dart` (71)، `fault_details_screen.dart` (48)، `reports_center_screen.dart` (46)، `settings_screen.dart` (43)، `sync_status_screen.dart` (37)، `diagnostic_common.dart` (35)، `common.dart` (33)، `remote_health_score_card.dart` (32)، `history_screen.dart` (30)، `vehicle_health_record_screen.dart` (28)، `report_preview.dart` (26)، `vehicle_image_editor.dart` (25)، `vehicle_systems_screen.dart` (12) |

حتى لو فُعّلت الإنجليزية فستبقى مشتركات كثيرة عربية: `StatusTone.label`، `formatRecordTime`، `formatTripDuration`، `EmptyState.retryLabel`، `ErrorBanner`، وتسميات النماذج (`TripCompleteness.label` وغيرها).

**الاتجاه:** القيم التقنية (VIN، أكواد، ردود خام، أوامر) تُفرض LTR، والأكواد داخل النص العربي تُعزل بمحرفي `U+2066`/`U+2069` في `AssistantMarkdown` و`odometer_sync_widgets.dart`. خريطة المسار و`_DeviationBar` مفروضتان LTR عمداً. `AppPageTransitions` والهياكل يعكسان الحركة حسب الاتجاه.

### جرد الأصول — `assets/`

| الملف | الحجم | الاستعمال | مُعلن في `pubspec.yaml` |
|---|---|---|---|
| `assets/fonts/Inter-Variable.ttf` | 876,576 بايت | خط الواجهة الأساسي | نعم، عائلة `Inter` |
| `assets/fonts/Tajawal-Regular.ttf`، `assets/fonts/Tajawal-Bold.ttf` | 60,364 و59,988 | بديل العربية (400 و700) | نعم، عائلة `Tajawal` |
| `assets/fonts/Amiri-Regular.ttf`، `assets/fonts/Amiri-Bold.ttf` | 431,116 و413,480 | تقارير PDF فقط (`lib/services/report_service.dart:292`) | ضمن مجلد `assets/fonts/` لا كعائلة |
| `assets/fonts/OFL-Inter.txt`، `assets/fonts/OFL-Tajawal.txt` | 4,377 و4,464 | نصوص الترخيص؛ لا ملف ترخيص لخط Amiri | ضمن المجلد |
| `assets/sounds/drivescope_critical.wav` | 74,132 (1.68 ث) | صوت التنبيه الحرج | نعم |
| `assets/sounds/drivescope_warning.wav` | 22,976 (0.52 ث) | صوت التحذير | نعم |
| `assets/vehicle_catalog/catalog.json` | 1,650,234 | كتالوج المركبات بلا إنترنت، إصدار `2026.12.07`، `schema` 1: 157 ماركة، 1938 طرازاً، 2015 جيلاً، 8790 محركاً، 280 رمز WMI | نعم |
| `assets/icons/obd_logo.svg` | **0 بايت** | لا استعمال في الكود | لا |

الصوتان: WAV PCM 16-bit أحادي 22,050 Hz. على Android نسخة منهما في `android/app/src/main/res/raw/`، وعلى iOS تُنسخان من الأصول إلى `Library/Sounds` وقت التشغيل (`lib/services/system_notifier.dart:232`). الكتالوج يولّده `tool/vehicle_catalog/build_catalog.dart`.

<a id="s10"></a>

## 10. الخدمات والأصناف والدوال

جدول لكل ملفات `lib/`. الأعداد والأصناف مستخرجة آلياً من الكود، وأهم الدوال مشروحة في أقسام الميزات. مجموعات دوال `AppController` بأسطرها في [القسم 4](#s4).

### الجذر (8)

| الملف | الأسطر | المسؤولية | الأصناف والدوال العامة |
|---|---|---|---|
| `lib/ble_obd_service.dart` | 1626 | رابط BLE: أذونات، بحث، اتصال، إعادة اتصال، مصافحة، طابور أوامر، تأطير ووسوم | `ObdConnectionStatus` `CommandPriority` `VehicleLinkState` `FirmwareInfo` `DeviceRuntimeStatus` `BleLinkStats` `DiscoveredObdDevice` `BleObdService` |
| `lib/history_repository.dart` | 56 | سجل العمليات المحلي (آخر 100 سجل) | `HistoryRepository` |
| `lib/main.dart` | 377 | الإقلاع، `MaterialApp`، سياسات الوصول والحركة، اللافتات الحرجة | `ObdScannerApp` `SplashScreen` `AppPolicies` `main()` |
| `lib/models.dart` | 158 | نماذج عامة: سجل الفحص وقراءة PID | `PidReading` `InspectionRecord` `VehicleDetailsRecord` `encodeHistory()` `decodeHistory()` |
| `lib/obd_frames.dart` | 392 | فك إطارات عدة وحدات ECU وISO-TP وUDS وMode 06 | `EcuPayload` `ObdFrameParser` `DtcCodec` `UdsDtc` `UdsResponse` `UdsParser` `MonitorTestResult` |
| `lib/obd_pid_catalog.dart` | 743 | كتالوج PIDs للوضع 01 ومعادلاتها ومستويات القراءة | `PidCategory` `PidTier` `PidDefinition` `PidCatalog` |
| `lib/obd_protocol.dart` | 1010 | ثوابت الأوامر، تصنيف الأخطاء، فك الردود، حالة MIL والجاهزية | `MilStatus` `MilReadinessTest` `ObdCommands` `ObdErrorKind` `ObdProtocolException` `ObdResponseClassifier` `ObdParser` |
| `lib/vehicle_details_repository.dart` | 82 | واجهة تفاصيل المركبة فوق عميل إدارة المركبات | `VehicleDetailsRepository` |

### المتحكمات (4)

| الملف | الأسطر | المسؤولية | الأصناف والدوال العامة |
|---|---|---|---|
| `lib/controllers/app_controller.dart` | 5823 | المتحكم المركزي: الحالة والتنسيق بين كل الخدمات | `AppController` |
| `lib/controllers/app_controller_assistant.dart` | 438 | امتداد يربط المساعد ببيانات المتحكم (المرفقات والسياق) | `AssistantVehicleOverview` |
| `lib/controllers/app_controller_monitoring.dart` | 1049 | جزء المراقبة: المنفذ، الحدود، المزامنة، الخلفية، دورة حياة التطبيق | — |
| `lib/controllers/app_scope.dart` | 29 | `InheritedNotifier` الذي يوصل المتحكم بالواجهة | `AppScope` |

### البيانات والتخزين (11)

| الملف | الأسطر | المسؤولية | الأصناف والدوال العامة |
|---|---|---|---|
| `lib/data/baseline_store.dart` | 194 | تخزين حالة جمع خط الأساس لكل مركبة | `BaselineStoreLoadResult` `CachedBaselineComparison` `BaselineStore` |
| `lib/data/health_record_repository.dart` | 85 | واجهة مستودع سجل الصحة والأخطاء المشتركة | `HealthRepositoryException` `HealthRecordRepository` |
| `lib/data/local_health_repository.dart` | 719 | سجل الصحة المحلي: ملف، فحوص، أكواد، قراءات، صيانة | `LocalHealthRecordRepository` |
| `lib/data/maintenance_plan_store.dart` | 242 | تخزين بنود الصيانة وقراءات العداد | `MaintenancePlanSnapshot` `MaintenancePlanStore` |
| `lib/data/odometer_ledger_store.dart` | 45 | تخزين سجل مزامنة العداد | `OdometerLedgerStore` |
| `lib/data/pending_submission_queue.dart` | 643 | صندوق الإرسال المؤجل (Outbox) | `PendingSubmissionKind` `PendingSubmission` `PendingSubmissionQueue` |
| `lib/data/remote_health_repository.dart` | 524 | سجل الصحة على الخادم، وعنوان الخادم الافتراضي | `HealthApiConfig` `RemoteHealthRecordRepository` |
| `lib/data/trip_route_storage.dart` | 157 | ملفات نقاط مسار الرحلات | `TripRouteStorage` `FileTripRouteStorage` `MemoryTripRouteStorage` `isSafeTripId()` `decodeTripRoute()` `encodeTripRoute()` |
| `lib/data/trip_store.dart` | 336 | تخزين الرحلات والرحلة الجارية | `TripLoadResult` `TripSnapshotLoad` `TripStore` |
| `lib/data/vehicle_image_store.dart` | 84 | ملفات صور المركبات | `VehicleImageFileStore` `AppSupportImageFileStore` `MemoryImageFileStore` `isSafeImageFileName()` |
| `lib/data/vehicle_spec_store.dart` | 96 | مواصفات المركبات محلياً | `VehicleSpecStore` |

### النماذج (23)

| الملف | الأسطر | المسؤولية | الأصناف والدوال العامة |
|---|---|---|---|
| `lib/models/ai_assistant.dart` | 1642 | نماذج المساعد: محادثات، رسائل، بطاقات، مصادر، إجراءات | `AssistantRole` `AssistantMessageStatus` `AssistantInfoKind` `AssistantConfidence` `AssistantDataSufficiency` `AssistantSourceType` `AssistantActionType` `AssistantFeedbackType` `AssistantSuggestionOrigin` و26 غيرها |
| `lib/models/backend_analysis.dart` | 813 | نماذج التحليل المتعدد ودرجة الصحة من الخادم | `AnalysisJobStatus` `CauseLikelihood` `RelatedFaultGroup` `RootCauseHypothesis` `RecurringFaultInfo` `SensorDegradationInfo` `RepairPriorityItem` `FutureRiskInfo` `MultiSessionAnalysisResult` و4 غيرها |
| `lib/models/baseline.dart` | 860 | نماذج خط الأساس وإحصاءاته | `SensorConditionStats` `BaselineLocalStatus` `BaselineCompletenessEntry` `BaselineCompleteness` `BaselineCollectionBatch` `PreliminaryReferenceSource` `PreliminaryComparisonItem` `BaselineDeviation` `BaselineRepairItem` و3 غيرها |
| `lib/models/diagnostic_scan.dart` | 557 | نتيجة الفحص الشامل وحالات الأنظمة | `ScanStepStatus` `ScanStepResult` `VehicleSystemId` `SystemScanState` `SystemScanStatus` `DiscoveredEcu` `ScannedDtc` `FreezeFrameValue` `FreezeFrameRecord` و3 غيرها |
| `lib/models/dtc_analysis.dart` | 360 | رد خدمة تحليل الأكواد | `DtcFault` `DtcAnalysisResult` `isValidDtcCode()` |
| `lib/models/dtc_analysis_context.dart` | 138 | أدلة المركبة المرفقة بطلب التحليل | `DtcEvidenceReading` `DtcEvidenceHistory` `DtcAnalysisContext` |
| `lib/models/fault_insight.dart` | 359 | نموذج بطاقة العطل المختصرة والخطورة | `FaultSeverityLevel` `FaultObservation` `SuspectedComponent` `FaultActionKind` `FaultAction` `RelatedFaultGroup` `FaultInsightSource` `FaultInsight` `faultSeverityOf()` |
| `lib/models/live_sample.dart` | 36 | لقطة دورة قراءة واحدة | `LiveSample` |
| `lib/models/live_value.dart` | 91 | حالة قراءة حية في اللوحة (قيمة، تاريخ، قِدم) | `LivePoint` `LiveValue` |
| `lib/models/maintenance_plan.dart` | 351 | فئات الصيانة وبنودها وحالة الاستحقاق | `MaintenanceCategory` `MaintenancePlanItem` `MaintenanceDueState` `MaintenanceDueBasis` `MaintenanceDueStatus` `maintenanceCalendarDate()` `formatMaintenanceKm()` |
| `lib/models/monitoring.dart` | 340 | حالات المراقبة وتفضيلاتها ومصدر الحدود | `MonitoringStatus` `MonitoringPauseReason` `MonitoringInputs` `MonitoringStatusResult` `ThresholdSource` `MonitoringPreferences` `deriveMonitoringStatus()` |
| `lib/models/odometer.dart` | 211 | قراءة العداد ومصدرها | `OdometerSource` `OdometerReading` `ServerOdometer` |
| `lib/models/odometer_ledger.dart` | 380 | سجل الرحلات المطبّقة على العداد وتاريخه | `AppliedTrip` `OdometerSyncState` `OdometerUpdateCause` `OdometerUpdateRecord` `OdometerConflict` `OdometerLedger` |
| `lib/models/protocol_detection.dart` | 806 | فك `DET?` و`PROTOS?` و`DETLOG?` ومراحل الاتصال بالمركبة | `ObdProtocolOption` `ObdProtocolCatalog` `InitResultKind` `DetectionState` `DetectionStatus` `DetectionLogEntry` `DetectionLogPage` `VehicleConnectionPhase` `protocolLabel()` و7 غيرها |
| `lib/models/sensor_anomaly.dart` | 486 | نوع الشذوذ ودورة حياته وتفاصيله | `SensorAnomalyType` `SensorAnomalyStatus` `SensorStatus` `SensorAnomalyDetails` `SensorAnomalyRecord` `SensorReferenceRange` |
| `lib/models/trip.dart` | 552 | ملخص الرحلة وسبب انتهائها واكتمالها | `TripCompleteness` `TripEndReason` `TripMethods` `TripSummary` `TripTotals` |
| `lib/models/trip_location.dart` | 184 | نقاط المسار وقواعد قبولها (`TripRoutePolicy`) | `TripLocationSource` `TripLocationPoint` `TripRoutePolicy` `TripRoute` `TripRouteInfo` |
| `lib/models/vehicle_catalog_data.dart` | 636 | نماذج كتالوج الشركات والموديلات والمحركات | `VehicleFuelType` `VehicleTransmissionType` `VehicleBodyType` `VehicleDriveType` `VehicleMarket` `CatalogYears` `CatalogEngine` `CatalogGeneration` `CatalogModel` و4 غيرها |
| `lib/models/vehicle_health.dart` | 1666 | نماذج سجل الصحة والأنظمة والخطورة والملاحظات | `HealthSystem` `HealthStatus` `FindingSeverity` `FindingKind` `DtcState` `ObservationOrigin` `DataQuality` `ScanMode` `ScanStatus` و16 غيرها |
| `lib/models/vehicle_image.dart` | 201 | حالة صورة المركبة ومزامنتها | `VehicleImageSyncState` `CustomVehicleImageMeta` `RemoteVehicleImage` |
| `lib/models/vehicle_management.dart` | 307 | نموذج المركبة والتحقق من VIN | `VehicleVin` `Vehicle` `VehicleTelemetry` `PagedResult` `VehicleWithLatestTelemetry` `VehicleSearchQuery` `VehicleTelemetryQuery` |
| `lib/models/vehicle_notification.dart` | 680 | نموذج الإشعار وأنواعه وروابطه | `NotificationSeverity` `NotificationOrigin` `VehicleNotificationType` `NotificationCategory` `NotificationLinkKind` `NotificationLink` `VehicleNotification` |
| `lib/models/vehicle_specs.dart` | 498 | مواصفات المركبة ونتيجة فك VIN | `VehicleSpecSource` `VehicleSpecs` `VinDecodeSource` `VinDecodeResult` |

### الخدمات (50)

| الملف | الأسطر | المسؤولية | الأصناف والدوال العامة |
|---|---|---|---|
| `lib/services/ai_response_condenser.dart` | 237 | تقسيم رد المساعد إلى خلاصة وبقية | `CondensedResponse` `AIResponseCondenser` |
| `lib/services/alert_dispatcher.dart` | 166 | تسليم التنبيهات: لافتة، إشعار نظام، تذكير | `AlertDispatcher` |
| `lib/services/arabic_shaper.dart` | 345 | تشكيل النص العربي لملفات PDF | `shapeArabic()` |
| `lib/services/assistant_context_builder.dart` | 827 | بناء سياق المساعد من سجلات التطبيق | `AssistantContextBuilder` |
| `lib/services/background_monitor_host.dart` | 192 | الخدمة الأمامية على Android | `BackgroundMonitorHost` `NoopBackgroundMonitorHost` `ForegroundServiceMonitorHost` |
| `lib/services/baseline_collector.dart` | 777 | جمع إحصاءات خط الأساس | `PlausibleRange` `BaselineCollectorConfig` `BaselineSampleOutcome` `BaselineCollectorRestore` `BaselineCollector` |
| `lib/services/baseline_controller.dart` | 509 | إدارة الجمع والإرسال والمقارنة | `BaselineRemoteState` `BaselineController` |
| `lib/services/concise_text.dart` | 46 | اختصار النصوص الطويلة للعرض | `stripMarkdown()` `conciseText()` |
| `lib/services/diagnostic_scan_service.dart` | 1343 | الفحص الشامل والقراءات المفردة والحية | `DiagnosticScanService` |
| `lib/services/dtc_analysis_response_mapper.dart` | 350 | تحويل رد التحليل إلى بطاقات أعطال | `DTCAnalysisResponseMapper` |
| `lib/services/dtc_analysis_service.dart` | 407 | عميل `POST /api/analyze/dtc` | `DtcAnalysisErrorKind` `DtcAnalysisException` `DtcAnalysisService` |
| `lib/services/dtc_change_detector.dart` | 151 | الفرق بين فحصين متتاليين | `DtcSnapshot` `DtcStatusChange` `DtcChangeSet` `dtcStateRank()` `diffDtcSnapshots()` |
| `lib/services/dtc_classifier.dart` | 469 | تصنيف محلي للأكواد | `LocalDtcAssessment` `DtcAlertClassifier` `dtcSystemFor()` `isCoolingDtc()` `isManufacturerSpecificDtc()` `isMisfireDtc()` `dtcConditionKeysFor()` `relatedDtcsFor()` |
| `lib/services/dtc_component_guide.dart` | 709 | إرشاد محلي لعائلات الأكواد | `DtcGuide` `DtcComponentGuide` |
| `lib/services/freematics_gnss_service.dart` | 108 | قراءة موقع الجهاز عبر BLE | `GnssStatus` `FreematicsGNSSService` |
| `lib/services/health_analysis_engine.dart` | 1420 | درجة الصحة والملاحظات والاتجاهات | `HealthAnalysisEngine` |
| `lib/services/health_backend_api.dart` | 1889 | العميل الرئيسي للخادم (كل ما تحت `health/vehicles`) | `HealthApiErrorKind` `HealthApiException` `HealthApiPage` `HealthBackendApi` |
| `lib/services/local_alert_rules.dart` | 2459 | قواعد التنبيه المحلية وحدودها والانحراف التدريجي | `AlertThresholds` `PotentialAnomaly` `RecoveredCondition` `LiveAlertEvaluation` `LiveAlertEvaluator` `BaselineDriftResult` `LocalAlertRules` `detectBaselineDrift()` |
| `lib/services/maintenance_center_controller.dart` | 609 | حالة مركز الصيانة والعداد | `MaintenanceCenterController` |
| `lib/services/maintenance_planner.dart` | 329 | حساب استحقاق بنود الصيانة | `MaintenancePlanner` `addCalendarMonths()` `dueSoonSummary()` |
| `lib/services/monitoring_settings.dart` | 258 | تفضيلات المراقبة والحدود ولقطة الأعطال | `MonitoringSettings` |
| `lib/services/multi_session_aggregator.dart` | 484 | تجميع الجلسات لطلب التحليل المتعدد | `buildMultiSessionPayload()` |
| `lib/services/notification_center.dart` | 672 | مخزن الإشعارات ومنع التكرار وحد المعدّل | `NotificationCenter` |
| `lib/services/odometer_conflict_resolver.dart` | 152 | اختيار القراءة المرجعية وحساب مساهمة الرحلات | `OdometerReadingDecision` `OdometerConflictResolver` |
| `lib/services/odometer_synchronization_service.dart` | 744 | مزامنة العداد من الرحلات والخادم | `OdometerReliability` `MaintenanceOdometerSyncHandler` `OdometerSynchronizationService` |
| `lib/services/operating_condition.dart` | 184 | تصنيف ظرف التشغيل | `OperatingCondition` `AmbientBand` `OperatingConditionThresholds` `OperatingConditionResult` `OperatingConditionClassifier` |
| `lib/services/record_ai_analysis.dart` | 70 | واجهة تحليل السجل المحفوظ (غير موصولة بخادم) | `RecordAiAnalysisService` `RecordAiAnalysisRequest` `RecordAiAnalysis` `RecordAiSection` `UnavailableRecordAiAnalysisService` `RecordAiUnavailableException` |
| `lib/services/related_faults_analyzer.dart` | 149 | علاقات محتملة بين الأعطال | `RelatedFaultsAnalyzer` |
| `lib/services/report_service.dart` | 1147 | توليد تقارير PDF | `DiagnosticReportData` `ReportType` `ReportOptions` `ReportSection` `DiagnosticReportService` `maskVinForReport()` |
| `lib/services/sensor_anomaly_tracker.dart` | 457 | سجل حلقات الشذوذ ودورة حياتها | `SensorAnomalyTracker` |
| `lib/services/sensor_reference.dart` | 120 | النطاق المتوقع للحساس ومصدره | `referenceRangesFor()` |
| `lib/services/street_tile_service.dart` | 288 | جلب بلاطات الخريطة وتخزينها | `StreetMapConfig` `StreetTileService` |
| `lib/services/system_notifier.dart` | 381 | إشعارات نظام التشغيل وقنواتها وأصواتها | `SystemAlert` `SystemNotificationTap` `SystemNotifier` `NoopSystemNotifier` `LocalSystemNotifier` `systemNotificationIdFor()` |
| `lib/services/trip_disconnect_handler.dart` | 59 | تأكيد فقد التواصل أثناء الرحلة | `TripDisconnectHandler` |
| `lib/services/trip_fuel_consumption_calculator.dart` | 112 | استهلاك الوقود للرحلة | `TripFuelProvenance` `TripFuelReliability` `TripFuelUnavailableReason` `TripFuelConsumption` `TripFuelConsumptionCalculator` |
| `lib/services/trip_log_controller.dart` | 530 | إدارة تسجيل الرحلات وسجلها | `TripLogController` |
| `lib/services/trip_odometer_update_handler.dart` | 124 | قبول الرحلة أو رفضها للعداد | `TripOdometerRejection` `TripOdometerUpdateHandler` |
| `lib/services/trip_recorder.dart` | 781 | حساب رحلة واحدة من اللقطات | `TripRecorder` `TripCompletenessAssessment` |
| `lib/services/trip_route_tracking_service.dart` | 286 | تسجيل مسار الرحلة وتصفيته | `TripRouteFilter` `TripRouteTrackingService` |
| `lib/services/user_last_active_tracker.dart` | 154 | آخر نشاط للمستخدم (لرسالة العودة) | `WelcomeBackPolicy` `WelcomeBackReturn` `UserLastActiveTracker` |
| `lib/services/vehicle_assistant_controller.dart` | 1473 | حالة المساعد: محادثات، إرسال، بث، استعادة | `AssistantIssueKind` `AssistantIssue` `AssistantRequestPhase` `VehicleAssistantController` |
| `lib/services/vehicle_catalog.dart` | 735 | كتالوج المركبات المضمّن والبحث فيه | `VehicleCatalogOnlineException` `VehicleCatalog` |
| `lib/services/vehicle_image_processing.dart` | 292 | قص الصورة وضغطها وإزالة بياناتها الوصفية | `VehicleImageException` `VehicleImageFormat` `VehicleImageLimits` `NormalizedCrop` `VehicleImageRequest` `ProcessedVehicleImage` `NormalizedVehicleImage` `sniffImageFormat()` `centerCropFor()` و6 غيرها |
| `lib/services/vehicle_image_repository.dart` | 398 | صورة المركبة: محلي وخادم ومرجعي | `VehicleImageRemote` `HealthApiVehicleImageRemote` `VehicleImageSyncRequest` `VehicleImageRepository` |
| `lib/services/vehicle_image_service.dart` | 304 | صور مرجعية من مصدر عام | `VehicleImageService` `VehicleImage` |
| `lib/services/vehicle_logo_service.dart` | 252 | شعارات الشركات | `VehicleLogoService` |
| `lib/services/vehicle_management_api.dart` | 348 | تسجيل المركبات والبحث والمواصفات | `VehicleApiException` `VehicleManagementApi` `VehicleSpecsRemote` `HttpVehicleManagementApi` |
| `lib/services/vehicle_monitor.dart` | 334 | جدولة الفحص الدوري وجمع الحساسات | `MonitorDtcRead` `VehicleMonitorPort` `VehicleMonitor` |
| `lib/services/vin_decoder.dart` | 628 | فك VIN محلياً وعبر NHTSA | `VinDecoder` |
| `lib/services/welcome_back_message_service.dart` | 256 | نصوص رسالة العودة | `WelcomeBackContext` `WelcomeBackScenario` `WelcomeBackMessage` `WelcomeBackMessageService` |

### الشاشات (39)

| الملف | الأسطر | المسؤولية | الأصناف والدوال العامة |
|---|---|---|---|
| `lib/screens/ai_analysis_screen.dart` | 2836 | شاشة التحليل الذكي للجلسات | `AiAnalysisScreen` `buildAiAnalysisReportSections()` `buildMultiSessionComparisonSections()` |
| `lib/screens/all_tools_screen.dart` | 34 | شاشة كل الأدوات | `AllToolsScreen` |
| `lib/screens/assistant_navigation.dart` | 424 | تحويل إجراءات المساعد ومصادره إلى شاشات | `AssistantActionCheck` `checkAssistantAction()` `runAssistantAction()` `assistantSourceBlockReason()` `openAssistantSource()` `showAssistantSensorChart()` |
| `lib/screens/baseline_screen.dart` | 1440 | شاشة خط الأساس | `BaselineScreen` |
| `lib/screens/device_management_screen.dart` | 914 | شاشة إدارة الجهاز | `DeviceManagementScreen` |
| `lib/screens/diagnostic_common.dart` | 537 | عناصر ودوال تنسيق مشتركة لشاشات التشخيص | `DiagCard` `DiagInfoRow` `DiagTag` `DiagNotice` `LegacyFirmwareNotice` `SeverityTag` `VehicleReadTarget` `severityToneOf()` `faultSeverityTone()` و5 غيرها |
| `lib/screens/diagnostic_scanner_screen.dart` | 2210 | شاشة الفحص الشامل | `DiagnosticScannerScreen` |
| `lib/screens/fault_details_screen.dart` | 1007 | تفاصيل كود عطل | `FaultDetailsScreen` |
| `lib/screens/faults_screen.dart` | 934 | تبويب الأعطال | `DtcSystem` `FaultsScreen` |
| `lib/screens/health_screen.dart` | 1950 | تبويب صحة المركبة | `HealthScreen` |
| `lib/screens/history_screen.dart` | 520 | سجل التشخيص المحلي | `HistoryScreen` |
| `lib/screens/home_screen.dart` | 1620 | الرئيسية، واختيار المركبة، ونموذج إضافتها | `HomeScreen` |
| `lib/screens/home_widgets/home_connection.dart` | 341 | مرحلة الاتصال وشارتها وبطاقة الترحيب | `HomeConnectionPhase` `HomeConnectionStrings` `HomeConnectionBadge` `WelcomeCollapseSlot` `WelcomeFlightLayer` `BadgeReceivePulse` `homeConnectionPhase()` |
| `lib/screens/home_widgets/home_quick_tools.dart` | 221 | الأدوات المميزة و«عرض المزيد» | `HomeQuickToolsSection` `ComprehensiveScanToolCard` `MaintenanceCenterToolCard` `TripsToolCard` `QuickToolCard` `ViewAllToolsButton` |
| `lib/screens/home_widgets/quick_ai_bar.dart` | 262 | شريط المساعد السريع وزر السجل | `QuickAIConversationBar` `QuickAIConversationIcon` `QuickAIConversationInput` `QuickAIConversationButton` `HeaderHistoryButton` `openQuickAIConversation()` |
| `lib/screens/home_widgets/smart_welcome_back_card.dart` | 409 | بطاقة العودة بعد الغياب | `SmartWelcomeBackCard` `UpdateOdometerButton` `UpdateVehicleDetailsButton` `DismissWelcomeBackButton` |
| `lib/screens/home_widgets/vehicle_card.dart` | 976 | بطاقة المركبة الرئيسية | `HomeVehicleCard` `VehicleHeroImage` `VehicleHeroImageContainer` |
| `lib/screens/home_widgets/vehicle_overview.dart` | 613 | ملخص المركبة، وشبكة الأدوات، وفتح روابط الإشعارات | `VehicleOverviewCard` `AppToolEntry` `AppToolIds` `ToolsHub` `HomeNotificationBell` `appTools()` `openMaintenanceCenter()` `openMonitoringSettings()` `buildNotificationsScreen()` و1 غيرها |
| `lib/screens/home_widgets/vehicle_overview_carousel.dart` | 1068 | دوّار: المفضلة والحالة والصيانة | `VehicleOverviewCarousel` `VehicleOverviewPageIndicator` `FavoriteLiveGaugesPage` `FavoriteGaugesEmptyState` `OpenLiveDataButton` `VehicleHealthStatusPage` `MaintenanceOverviewPage` `OverdueMaintenanceSummary` `UpcomingMaintenanceSummary` و3 غيرها |
| `lib/screens/home_widgets/vehicle_specs_editor.dart` | 146 | ورقة تعديل مواصفات المركبة | `showVehicleSpecsEditor()` |
| `lib/screens/live_data_screen.dart` | 2784 | شاشة البيانات الحية والتسجيل | `LiveDataScreen` `FavoriteSensorGaugeCard` `SensorStatusChip` `sensorStatusColor()` `sensorStatusIcon()` |
| `lib/screens/main_shell.dart` | 312 | الهيكل الرئيسي وتبويباته الخمسة | `MainShell` `MainShellState` `openFaultsTab()` `openToolsTab()` `openAssistantTab()` `openHealthTab()` |
| `lib/screens/maintenance_center_screen.dart` | 2320 | مركز الصيانة | `MaintenanceCenterScreen` `maintenanceStateColor()` `maintenanceStateIcon()` `maintenanceCategoryIcon()` `maintenanceRemainingText()` |
| `lib/screens/monitoring_settings_screen.dart` | 593 | إعدادات المراقبة والحدود | `MonitoringSettingsScreen` |
| `lib/screens/notifications_screen.dart` | 1651 | مركز التنبيهات وتفضيلاته | `NotificationsScreen` `MonitoringStatusStrip` `NotificationBellButton` `notificationSeverityColor()` `notificationTypeIcon()` `showNotificationPreferencesSheet()` |
| `lib/screens/report_preview.dart` | 414 | معاينة PDF وخيارات التقرير | `ReportPreviewPage` `openPdfPreview()` `defaultReportFileName()` `defaultReportOptions()` `showReportOptionsSheet()` |
| `lib/screens/reports_center_screen.dart` | 623 | مركز التقارير | `ReportsCenterScreen` `reportActionLabel()` |
| `lib/screens/settings_screen.dart` | 505 | الإعدادات والمنفذ اليدوي والسجل التقني | `SettingsScreen` |
| `lib/screens/sync_status_screen.dart` | 462 | حالة المزامنة وعناصر الصندوق | `SyncStatusScreen` |
| `lib/screens/trip_details_cards.dart` | 622 | بطاقات تفاصيل الرحلة | `TripSummaryCard` `TripRouteSection` `ViewTripRouteButton` `TripOdometerSummaryCard` `TripFuelSummaryCard` `TripDataCompletenessIndicator` `TripSyncStatusIndicator` `TripRoutesDeleteButton` `TripDetailRow` و1 غيرها |
| `lib/screens/trip_route_screen.dart` | 897 | رسم مسار الرحلة | `TripRouteScreen` `TripRouteProjection` `TripRouteMap` `FitTripRouteButton` `TripStreetToggle` `TripStartMarker` `TripEndMarker` `openTripRoute()` `niceScaleMeters()` |
| `lib/screens/trip_street_layer.dart` | 180 | طبقة خرائط الشوارع | `TripStreetLayer` `streetTileRect()` `visibleStreetTiles()` |
| `lib/screens/trips_screen.dart` | 974 | سجل الرحلات وتفاصيلها | `TripsScreen` `CompletenessChip` `completenessColor()` `showTripDetails()` `formatTripDuration()` `formatKm()` `formatPercent()` |
| `lib/screens/vehicle_assistant_screen.dart` | 2007 | المساعد: الصفحة الرئيسية والمحادثة | `AskAssistantButton` `VehicleAssistantScreen` `AssistantConversationScreen` `openVehicleAssistant()` `renameAssistantConversation()` `deleteAssistantConversation()` `shareAssistantAnswer()` `showAssistantAttachSheet()` |
| `lib/screens/vehicle_connection_card.dart` | 960 | بطاقة كشف البروتوكول وأدواته | `VehicleConnectionCard` |
| `lib/screens/vehicle_diagnostic_history_screen.dart` | 657 | سجل تشخيص المركبة من الخادم وتفاصيل الجلسة | `VehicleDiagnosticHistoryScreen` `DiagnosticRecordDetailsScreen` |
| `lib/screens/vehicle_health_record_screen.dart` | 248 | سجل صحة المركبة من الخادم | `VehicleHealthRecordScreen` |
| `lib/screens/vehicle_image_editor.dart` | 428 | قص صورة المركبة وتدويرها | `VehicleImageCropScreen` `pickVehicleImage()` `showVehicleImageOptions()` |
| `lib/screens/vehicle_systems_screen.dart` | 366 | حالة أنظمة المركبة من آخر فحص | `VehicleSystemsScreen` `VehicleSystemsList` |

### المكوّنات (15)

| الملف | الأسطر | المسؤولية | الأصناف والدوال العامة |
|---|---|---|---|
| `lib/widgets/ai_assistant_response_renderer.dart` | 114 | عرض رد المساعد: خلاصة ثم «إظهار المزيد» | `AIAssistantResponseRenderer` |
| `lib/widgets/app_motion.dart` | 1033 | رموز الحركة ومكوّناتها | `AppMotion` `MotionSettings` `AppHaptics` `MotionPress` `MotionEntrance` `MotionSwitcher` `MotionSkeleton` `SkeletonList` `AnimatedNumber` و7 غيرها |
| `lib/widgets/assistant_components.dart` | 1204 | نصوص المساعد وبطاقاته وزر الإرسال | `AssistantStrings` `AssistantMetaChips` `AssistantSectionView` `AssistantSourceTile` `AssistantDtcCardView` `AssistantSensorCardView` `AssistantMaintenanceText` `AssistantMaintenanceCardView` `AssistantChartView` و7 غيرها |
| `lib/widgets/assistant_markdown.dart` | 447 | عارض Markdown داخلي | `AssistantMarkdown` `assistantPlainText()` |
| `lib/widgets/common.dart` | 1169 | مكوّنات مشتركة: بطاقات، شارات، حالات فارغة، حوارات | `SectionHeader` `StatusPill` `FriendlyError` `ErrorBanner` `StateKind` `EmptyState` `MetricTile` `AdaptiveTileGrid` `ActionTile` و6 غيرها |
| `lib/widgets/diagnostic_fault_card.dart` | 731 | بطاقة العطل المختصرة | `FaultStrings` `DiagnosticFaultCard` `FaultCodeHeader` `FaultSeverityBadge` `FaultStatusBadge` `FaultBriefDescription` `FaultLikelyCauses` `SuspectedComponentSection` `FaultRecommendedAction` و4 غيرها |
| `lib/widgets/health_chart.dart` | 143 | مخطط مصغّر للحساسات | `SensorSparkline` |
| `lib/widgets/live_gauge.dart` | 587 | المقياس الدائري والمخطط الحي | `LiveGauge` `LiveGaugePainter` `LiveLineChart` `LiveLineChartPainter` |
| `lib/widgets/odometer_sync_widgets.dart` | 391 | حالة مزامنة العداد وسجله وتعارضاته | `OdometerSyncStatusIndicator` `OdometerUpdateHistory` `showOdometerUpdateHistory()` |
| `lib/widgets/page_information.dart` | 492 | زر وورقة معلومات الصفحة | `PageInfo` `PageInfoSection` `PageOperationPolicyContent` `PageInformationButton` `PageInformationSheet` `showPageInformation()` |
| `lib/widgets/remote_health_score_card.dart` | 513 | بطاقة درجة الصحة من الخادم | `RemoteHealthScoreCard` |
| `lib/widgets/vehicle_brand_logo.dart` | 134 | شعار الشركة | `VehicleBrandLogo` |
| `lib/widgets/vehicle_image_card.dart` | 353 | صورة المركبة وإجراءاتها | `VehicleImageCard` |
| `lib/widgets/vehicle_picker.dart` | 863 | منتقي الشركة والموديل والجيل | `VehiclePickerField` `VehicleYearPickerField` `PickerBadge` `VehiclePickerItem` `VehiclePickerSection` `VehiclePickerOutcome` `showVehiclePickerSheet()` `showVehicleYearPickerSheet()` |
| `lib/widgets/vehicle_spec_form.dart` | 1768 | نموذج مواصفات المركبة | `VehicleSpecField` `VehicleSpecDraft` `VehicleStepNumber` `VehicleStep` `VehicleSpecForm` `cleanVehicleName()` |

### الثيم (4)

| الملف | الأسطر | المسؤولية | الأصناف والدوال العامة |
|---|---|---|---|
| `lib/theme/app_colors.dart` | 301 | اللوحات ولون الإبراز والألوان الدلالية | `AppColors` `AppAccentColor` `StatusTone` `Palette` |
| `lib/theme/app_theme.dart` | 459 | `ThemeData` للوضعين | `AppTheme` |
| `lib/theme/app_tokens.dart` | 186 | رموز المسافات والزوايا والمقاسات والظلال | `AppSpace` `AppRadius` `AppFontSize` `AppTypeScale` `AppSizes` `AppElevation` `AppWindowSize` `AppBreakpoints` `ContentConstraint` |
| `lib/theme/app_theme_settings.dart` | 342 | أطقم الألوان، صيغة الحفظ، حساب التباين | `AppThemeColors` `AppThemePreset` `AppThemeSettings` `ThemeColorMath` |

<a id="s11"></a>

## 11. واجهات الخادم

### عناوين الخادم في الكود

عنوان الخادم الافتراضي مكتوب في أربعة مواضع، ويُشار إليه هنا بـ «عنوان الخادم»:

| العميل | موضع العنوان | قابل للتغيير |
|---|---|---|
| `HealthBackendApi` و`RemoteHealthRecordRepository` | `lib/data/remote_health_repository.dart:17` | نعم: `--dart-define=HEALTH_API_BASE_URL=...` وقت البناء |
| `HttpVehicleManagementApi` | `lib/services/vehicle_management_api.dart:80` | من المُنشئ فقط، و`lib/vehicle_details_repository.dart:12` يستعمل الافتراضي |
| `DtcAnalysisService` | `lib/services/dtc_analysis_service.dart:74` | من المُنشئ فقط، و`AppController` يستعمل الافتراضي (`lib/controllers/app_controller.dart:116`) |

لا توجد مكتبة شبكة غير `package:http` (`http: ^1.2.0`). لا يوجد WebSocket ولا FCM ولا WebView. البث الوحيد هو Server-Sent Events للمساعد الذكي.

### عملاء الشبكة

| العميل | الملف | الدور | المهلة | إعادة المحاولة داخل الطلب | المصادقة |
|---|---|---|---|---|---|
| `HealthBackendApi` | `lib/services/health_backend_api.dart` | التحليل المتعدد، درجة الصحة، خط الأساس، الصيانة، العداد، الرحلات، الإشعارات، الشذوذ، الصورة، المساعد | 30 ث؛ 120 ث للتحليل؛ البث 30 ث لأول بايت و45 ث صمت | حتى محاولتين إضافيتين (3 إجمالاً) | `Bearer` اختياري عبر `bearerToken`، ولا أحد يمرره |
| `RemoteHealthRecordRepository` | `lib/data/remote_health_repository.dart` | جلسات الفحص وسجل الصحة البعيد | 30 ث | لا | `Bearer` اختياري عبر `HealthApiConfig.bearerToken`، ولا أحد يمرره |
| `HttpVehicleManagementApi` | `lib/services/vehicle_management_api.dart` | تسجيل المركبة والبحث والمواصفات | 30 ث | لا | لا يرسل رأس تفويض إطلاقاً |
| `DtcAnalysisService` | `lib/services/dtc_analysis_service.dart` | شرح أكواد الأعطال | 90 ث | لا (إعادة بجسم أخف عند 413/400/422 فقط) | لا يرسل رأس تفويض إطلاقاً |
| `StreetTileService` | `lib/services/street_tile_service.dart` | مربعات خريطة الشوارع | 15 ث | بعد 30 ث لكل مربع | — |
| `VinDecoder` | `lib/services/vin_decoder.dart` | فك رقم الهيكل | 12 ث | لا | — |
| `VehicleCatalog.onlineModels` | `lib/services/vehicle_catalog.dart:637` | موديلات إضافية | 12 ث لكل طلب | لا | — |
| `VehicleImageService` | `lib/services/vehicle_image_service.dart` | صورة افتراضية للموديل | 10 ث | لا | — |
| `VehicleLogoService` | `lib/services/vehicle_logo_service.dart` | شعار الشركة | 10 ث | لا | — |
| `Image.network` | `lib/widgets/vehicle_image_card.dart:258` | تنزيل الصورة المصغّرة نفسها | افتراضي Flutter | لا | — |

`AppController` يبني العملاء كلهم بقيمهم الافتراضية (`lib/controllers/app_controller.dart:115` إلى `:125`، و`:302`). مستودع السجل المستعمل في كل عمليات الصحة هو المحلي `LocalHealthRecordRepository` (`:123`)، أما `remoteHealthRepository` فحقل مستقل يُستدعى في أماكن محددة فقط.

### جرد نقاط النهاية

مفتاح الأعمدة:

- **التوثيق**: «اختياري» = العميل يقدر على إرسال `Bearer`. «لا» = لا يدعمه بنفسه. منذ 2026-12-17 يضيف `SessionHttpClient` الرمز إلى كل العملاء بعد تسجيل الدخول. بلا حساب، وهو الوضع الحالي، كل الطلبات بلا مصادقة.
- **الإعادة**: «3» = ثلاث محاولات داخل الطلب بتأخير 1 ث ثم 2 ث. «0» = محاولة واحدة. «+ص» = يمر عبر صندوق الإرسال المؤجل.
- **الحالة**: «مستدعاة» = يصلها التطبيق بتركيبته الحالية. «غير مستدعاة» = الدالة موجودة ولا مستدعي لها.
- `{v}` = `vehicle:<serverId>` مرمّزاً كمقطع واحد (`vehicle%3A...`). المسارات نسبة إلى `/api`.

المجموع 70 نقطة على خادم المشروع (54 مستدعاة و16 غير مستدعاة)، إضافة إلى رابط تنزيل الصورة المخصصة الذي يحدده الخادم.

#### المركبات وتحليل الأكواد

دوال العميل في `lib/services/vehicle_management_api.dart` و`lib/services/dtc_analysis_service.dart`.

| الاسم | الطريقة | المسار | الغرض | التوثيق | المعاملات | دالة العميل ← المستدعي | الميزة/الشاشة | الإعادة | التخزين المؤقت | الحالة |
|---|---|---|---|---|---|---|---|---|---|---|
| تسجيل مركبة | POST | `/vehicles/` | إنشاء مركبة بـ VIN | لا | جسم | `registerVehicle` `:102` ← `lib/vehicle_details_repository.dart:25` ← `lib/controllers/app_controller.dart:516` | إضافة مركبة (`home_screen`) | 0 | `selected_vehicle_v1` بعد النجاح | مستدعاة |
| بحث المركبات | GET | `/vehicles/search/` | بحث بالاسم أو VIN | لا | `offset`، `limit` (1–100، 20)، `includeTotalCount`، وواحد على الأقل من `search`/`vin`/`vehicle_name` | `searchVehicles` `:140` ← `lib/screens/home_screen.dart:401` | اختيار مركبة، بتأخير كتابة 350 مللي ثانية | 0 | لا | مستدعاة |
| مواصفات المركبة | PUT | `/vehicles/{id}/specs/` | الجيل والمحرك والوقود | لا | `id` بلا بادئة، جسم | `updateVehicleSpecs` `:212` ← `lib/controllers/app_controller.dart:598` | محرر المواصفات والتسجيل | 0 +ص | `vehicle_specs_v1` | مستدعاة |
| مركبة واحدة | GET | `/vehicles/{id}/` | المركبة وآخر تليمترية | لا | `id` | `getVehicle` `:202` | — | 0 | لا | غير مستدعاة |
| حفظ تليمترية | POST | `/vehicles/{id}/telemetry/` | سرعة وجهد | لا | جسم | `storeTelemetry` `:155` | — | 0 | لا | غير مستدعاة |
| قراءة تليمترية | GET | `/vehicles/{id}/telemetry/` | صفحة قراءات | لا | `offset`، `limit`، `includeTotalCount`، `sort` | `getTelemetry` `:183` | — | 0 | لا | غير مستدعاة |
| شرح الأكواد | POST | `/analyze/dtc` | شرح ذكي لأكواد DTC | لا | حتى 100 كود في الطلب، وأدلة اختيارية | `analyzeCodes` `:143` ← `lib/controllers/app_controller.dart:2030` و`lib/screens/fault_details_screen.dart:104` و`lib/screens/vehicle_diagnostic_history_screen.dart:372`؛ و`completeCodes` `:90` ← `lib/controllers/app_controller.dart:1784` و`lib/screens/vehicle_diagnostic_history_screen.dart:430` | الفحص، المراقبة التلقائية، تفاصيل العطل، PDF | 0 | نتيجة الجلسة في الذاكرة، ثم `dtcAnalysis` داخل جلسة الفحص المحلية | مستدعاة |

#### سجل الصحة البعيد

دوال العميل في `lib/data/remote_health_repository.dart`. كلها بتوثيق «اختياري» ومحاولة واحدة (0) وبلا تخزين مؤقت.

| الاسم | الطريقة | المسار | الغرض | المعاملات | دالة العميل ← المستدعي | الميزة/الشاشة | الإعادة | الحالة |
|---|---|---|---|---|---|---|---|---|
| صفحة الجلسات | GET | `/health/vehicles/{v}/scans` | سجل الفحوصات | `limit` (20)، `offset` | `getScanPage` `:259` ← `lib/screens/vehicle_diagnostic_history_screen.dart:61`، `lib/screens/vehicle_health_record_screen.dart:49` | سجل التشخيص، سجل الصحة | 0 | مستدعاة |
| جلسة واحدة | GET | `/health/vehicles/{v}/scans/{scanId}` | تفاصيل جلسة، أو فحص وجودها قبل الحفظ | — | `getScanData` `:247` ← `lib/controllers/app_controller.dart:2230`، `lib/screens/vehicle_diagnostic_history_screen.dart:289` | حفظ على الخادم، التفاصيل | 0 | مستدعاة |
| حفظ جلسة | POST | `/health/vehicles/{v}/scans` | حفظ مؤكد | جسم | `saveScanConfirmed` `:285` ← `lib/controllers/app_controller.dart:2240` و`:4928` | زر الحفظ، المراقبة التلقائية | 0 +ص | مستدعاة |
| إلحاق تحليل | PATCH | `/health/vehicles/{v}/scans/{scanId}/analysis` | حفظ شرح الأكواد مع الجلسة | رأس `If-Match` = `updatedAt` | `updateScanAnalysis` `:271` ← `lib/screens/vehicle_diagnostic_history_screen.dart:373` | تفاصيل الجلسة | 0 | مستدعاة |
| الملف الشخصي | GET | `/health/vehicles/{v}/profile` | بيانات المركبة الصحية | — | `getProfile` `:183` ← `lib/screens/vehicle_health_record_screen.dart:43` | سجل الصحة | 0 | مستدعاة |
| سجل الأكواد | GET | `/health/vehicles/{v}/dtcs` | تاريخ الأعطال | — | `getDtcRecords` `:329` ← `lib/screens/vehicle_health_record_screen.dart:44` | سجل الصحة | 0 | مستدعاة |
| قراءات الحساسات | GET | `/health/vehicles/{v}/sensors` | قراءات محفوظة | `limit` (2000)، `key`، `since` | `getReadings` `:401` ← `lib/screens/vehicle_health_record_screen.dart:46` | سجل الصحة | 0 | مستدعاة |
| سجل الصيانة | GET | `/health/vehicles/{v}/maintenance` | سجلات الصيانة | — | `getMaintenance` `:450` ← `lib/screens/vehicle_health_record_screen.dart:48` | سجل الصحة | 0 | مستدعاة |
| حفظ الملف | PUT | `/health/vehicles/{v}/profile` | — | جسم | `saveProfile` `:196` | — | 0 | غير مستدعاة |
| كل الملفات | GET | `/health/vehicles/profiles` | — | — | `listProfiles` `:207` | — | 0 | غير مستدعاة |
| ملاحظة أكواد | POST | `/health/vehicles/{v}/dtcs/observations` | — | جسم | `recordDtcObservation` `:344` | — | 0 | غير مستدعاة |
| حدث مسح | POST | `/health/vehicles/{v}/dtcs/clear-events` | — | جسم | `recordManualClear` `:384` | — | 0 | غير مستدعاة |
| إرسال قراءات | POST | `/health/vehicles/{v}/sensors` | — | جسم | `addReadings` `:428` | — | 0 | غير مستدعاة |
| حفظ صيانة | PUT | `/health/vehicles/{v}/maintenance/{recordId}` | — | جسم | `saveMaintenance` `:465` | — | 0 | غير مستدعاة |
| حذف صيانة | DELETE | `/health/vehicles/{v}/maintenance/{recordId}` | — | — | `deleteMaintenance` `:479` | — | 0 | غير مستدعاة |
| ترحيل الهوية | POST | `/health/vehicles/{v}/migrate` | — | جسم | `migrate` `:492` | — | 0 | غير مستدعاة |
| حذف بيانات المركبة | DELETE | `/health/vehicles/{v}` | — | — | `deleteVehicleData` `:510` | — | 0 | غير مستدعاة |

الاستدعاءات التي تحمل الأسماء نفسها في `AppController` (مثل `healthRepository.saveMaintenance`) تذهب إلى المستودع **المحلي** لا إلى هذه المسارات. الدالتان `getScans` `:217` و`saveScan` `:236` بديلان لنفس مساري الجلسات ولا مستدعي بعيد لهما.

#### الصحة والرحلات والإشعارات

دوال العميل في `lib/services/health_backend_api.dart`، وكلها بتوثيق «اختياري».

| الاسم | الطريقة | المسار (بعد `/health/vehicles/{v}/`) | الغرض | المعاملات أو مفتاح التكرار | دالة العميل ← المستدعي | الميزة/الشاشة | الإعادة | التخزين المحلي | الحالة |
|---|---|---|---|---|---|---|---|---|---|
| تحليل جلسات | POST | `analysis/multi-session` | تحليل ذكي لـ 2–20 جلسة | المفتاح = `requestId` (`msa-...`) | `submitMultiSessionAnalysis` `:175` ← `lib/controllers/app_controller.dart:5140` | `ai_analysis_screen` | 3، مهلة 120 ث | `multi_analysis_v1.<v>` (10 نتائج) | مستدعاة |
| نتيجة تحليل | GET | `analysis/{analysisId}` | استطلاع مهمة معلّقة | — | `getAnalysis` `:200` ← `lib/controllers/app_controller.dart:5155`، `:5217` | `ai_analysis_screen` | 3 | نفسه | مستدعاة |
| قائمة التحليلات | GET | `analysis` | — | `limit`، `offset` | `listAnalyses` `:211` | — | 3 | — | غير مستدعاة |
| تقييم الدرجة | POST | `health-score/evaluate` | طلب حساب جديد | المفتاح = `requestId` (`score-...`) | `evaluateHealthScore` `:237` ← `lib/controllers/app_controller.dart:5033` | بعد حفظ جلسة بزر | 3، مهلة 120 ث | الذاكرة | مستدعاة |
| درجة الصحة | GET | `health-score` | آخر درجة | — | `getHealthScore` `:259` ← `lib/controllers/app_controller.dart:5002` | `remote_health_score_card` | 3 | الذاكرة | مستدعاة |
| سجل الدرجة | GET | `health-score/history` | رسم الدرجة | `limit` (30) | `getHealthScoreHistory` `:267` ← `lib/controllers/app_controller.dart:5003` | نفسها | 3 | الذاكرة | مستدعاة |
| دفعة خط الأساس | POST | `baseline/collections` | إرسال نافذة الجمع | المفتاح = `collectionId` | `submitBaselineCollection` `:292` ← `lib/controllers/app_controller.dart:4416` (و`:4906` للصندوق بلا مُضيف) | `baseline_screen` | 3 | `baseline_v1...` | مستدعاة |
| مقارنة خط الأساس | GET | `baseline` | نتيجة الخادم | — | `getBaseline` `:308` ← `lib/controllers/app_controller.dart:4419` | `baseline_screen` | 3 | نسخة محلية في `BaselineStore` | مستدعاة |
| حفظ خطة الصيانة | PUT | `maintenance-plan` | البنود وسجل العداد | جسم | `putMaintenancePlan` `:320` ← `lib/controllers/app_controller.dart:4897` | مركز الصيانة | 3 +ص | `maintenance_center.v1...` | مستدعاة |
| قراءة الخطة | GET | `maintenance-plan` | يُقرأ منها `odometerHistory` فقط | — | `getMaintenancePlan` `:335` ← `lib/controllers/app_controller.dart:4710` | العداد | 3 | سجل العداد | مستدعاة |
| إرسال قراءة عداد | POST | `odometer` | قراءة `ecu`/`manual`/`estimated` | المفتاح = `odo-<8 hex>` | `submitOdometer` `:343` ← `lib/controllers/app_controller.dart:4889` | العداد | 3 +ص | `odometer_sync.v1.ledger...` | مستدعاة |
| عداد الخادم | GET | `odometer` | القيمة التي حسبها الخادم | — | `getOdometer` `:447` ← `lib/controllers/app_controller.dart:4748` | العداد | 3 | سجل العداد | مستدعاة |
| إرسال رحلة | POST | `trips` | ملخص رحلة | المفتاح = `trip_id` | `submitTrip` `:375` ← `lib/controllers/app_controller.dart:4862` | الرحلات | 3 +ص | `trip_log_v1...` | مستدعاة |
| تغييرات الرحلات | GET | `trips` | رحلات أجهزة أخرى | `since`، `limit` (200)، `offset` | `listTrips` `:397` ← `lib/controllers/app_controller.dart:4784` | العداد والرحلات | 3 | المؤشر في سجل العداد | مستدعاة |
| حذف رحلة | DELETE | `trips/{tripId}` | حذف من كل الأجهزة | معرّف 1–200 حرف | `deleteTrip` `:433` ← `lib/controllers/app_controller.dart:4878` | `trips_screen` | 3 +ص | — | مستدعاة |
| تسجيل حي | POST | `live-recordings` | حتى 600 عينة | المفتاح = `recordingId` | `submitLiveRecording` `:462` ← `lib/controllers/app_controller.dart:4903` | البيانات الحية | 3 +ص | `live_recordings_v1.<v>` (20) | مستدعاة |
| جلب التنبيهات | GET | `notifications` | تنبيهات الخادم | `since` | `getNotifications` `:483` ← `lib/controllers/app_controller.dart:4957` | مركز الإشعارات | 3 | `vehicle_notifications_v1.items` | مستدعاة |
| حفظ تنبيه | POST | `notifications` | رفع تنبيه محلي | المفتاح = `notification:<id>` | `submitNotification` `:512` ← `lib/controllers/app_controller_monitoring.dart:932` | المراقبة | 3 +ص | نفسه | مستدعاة |
| حالات التنبيهات | PATCH | `notifications` | قراءة/إقرار/حل، 200 عنصر للطلب | جسم | `updateNotificationStates` `:556` ← `lib/controllers/app_controller_monitoring.dart:939` | مركز الإشعارات | 3 +ص | نفسه | مستدعاة |
| حالة تنبيه واحد | PATCH | `notifications/{id}` | — | جسم | `markNotificationRead` `:498`، `updateNotificationState` `:529` | — | 3 | — | غير مستدعاة |
| قراءة التفضيلات | GET | `notification-preferences` | — | — | `getNotificationPreferences` `:578` | — | 3 | — | غير مستدعاة |
| حفظ التفضيلات | PUT | `notification-preferences` | أنواع التنبيه والتسليم | جسم | `putNotificationPreferences` `:586` ← `lib/controllers/app_controller_monitoring.dart:942` | إعدادات المراقبة | 3 +ص | `vehicle_monitoring_v1.preferences` | مستدعاة |
| قراءة الحدود | GET | `alert-thresholds` | حدود المصنّع والمستخدم والمقترح | — | `getAlertThresholds` `:601` ← `lib/controllers/app_controller_monitoring.dart:822` | المراقبة | 3 | `vehicle_monitoring_v1.server_thresholds` | مستدعاة |
| حفظ الحدود | PUT | `alert-thresholds` | حدود المستخدم | جسم | `putAlertThresholds` `:608` ← `lib/controllers/app_controller_monitoring.dart:946` | إعدادات المراقبة | 3 +ص | `vehicle_monitoring_v1.preferences` | مستدعاة |
| حلقة شذوذ | PUT | `sensor-anomalies/{anomalyId}` | إنشاء أو تحديث حلقة | المعرّف في المسار | `upsertSensorAnomaly` `:627` ← `lib/controllers/app_controller_monitoring.dart:949` | المراقبة | 3 +ص | `sensor_anomalies_v1.<v>` (100) | مستدعاة |
| سجل الشذوذ | GET | `sensor-anomalies` | حلقات أجهزة أخرى | `since`، `status`، `limit` (100) | `getSensorAnomalies` `:643` ← `lib/controllers/app_controller_monitoring.dart:873` | المراقبة | 3 | نفسه | مستدعاة |
| نطاقات مقترحة | POST | `sensor-reference/suggest` | حدود يقترحها نموذج على الخادم | المفتاح = `sensor-reference:<v>` | `suggestSensorReference` `:666` ← `lib/controllers/app_controller_monitoring.dart:896` | المراقبة | 3، مهلة 120 ث | `vehicle_monitoring_v1.ai_reference` (30 يوماً) | مستدعاة |
| صورة المركبة | GET | `image` | بيانات الصورة المخصصة ورابطها | — | `getVehicleImage` `:698` ← `lib/services/vehicle_image_repository.dart:346` | بطاقة المركبة | 3 | ملف JPEG و`vehicle_images_v1.meta` | مستدعاة |
| رفع الصورة | PUT | `image` | استبدال الصورة (multipart) | المفتاح = `vehicle-image:<v>:<sha256>` | `uploadVehicleImage` `:718` ← `lib/services/vehicle_image_repository.dart:293` | محرر الصورة | 3 +ص | نفسه | مستدعاة |
| حذف الصورة | DELETE | `image` | استعادة الافتراضية | — | `deleteVehicleImage` `:777` ← `lib/services/vehicle_image_repository.dart:281` | محرر الصورة | 3 +ص | `vehicle_images_v1.pending_deletes` | مستدعاة |
| تنزيل الصورة | GET | `customImageUrl` من رد `image` | بايتات الصورة | — | `downloadVehicleImage` `:790` ← `lib/services/vehicle_image_repository.dart:361` | بطاقة المركبة | 0 | ملف JPEG | مستدعاة |
| قدرات الجهاز | PUT | `capabilities` | البروتوكول وPIDs وECUs | جسم | `putCapabilities` `:834` ← `lib/controllers/app_controller.dart:4900` | الفحص الشامل | 3 +ص | — | مستدعاة |
| بيانات تقرير | GET | `report-data` | — | `scanIds` مفصولة بفواصل | `getReportData` `:848` | — | 3 | — | غير مستدعاة |

#### المساعد الذكي

كل المسارات بعد `/health/vehicles/{v}/assistant/`، والدوال في `lib/services/health_backend_api.dart`، والمستدعي `lib/services/vehicle_assistant_controller.dart` من `vehicle_assistant_screen`. التوثيق «اختياري». لا تخزين محلي للمحادثات. المسارات ترفض محلياً أي عنوان خادم ليس HTTPS (`:1187`، الرمز `HTTPS_REQUIRED`). الـ 14 كلها مستدعاة.

| الاسم | الطريقة | المسار | المعاملات أو مفتاح التكرار | دالة العميل ← سطر المستدعي | الإعادة |
|---|---|---|---|---|---|
| إنشاء محادثة | POST | `conversations` | `requestId` (`conv-...`) | `createAssistantConversation` `:877` ← `:808` | 3 |
| قائمة المحادثات | GET | `conversations` | `limit` (20)، `offset`، `q` (يُقص إلى 100 حرف) | `listAssistantConversations` `:903` ← `:310`، `:353` | 3 |
| محادثة واحدة | GET | `conversations/{c}` | — | `getAssistantConversation` `:933` ← `:497` | 3 |
| إعادة تسمية | PATCH | `conversations/{c}` | `title` حتى 120 حرفاً | `renameAssistantConversation` `:948` ← `:398` | 3 |
| حذف محادثة | DELETE | `conversations/{c}` | — | `deleteAssistantConversation` `:967` ← `:422` | 3 |
| الرسائل | GET | `conversations/{c}/messages` | `limit` (50)، `offset` | `listAssistantMessages` `:978` ← `:500`، `:533` | 3 |
| إرسال بلا بث | POST | `conversations/{c}/messages` | `requestId` (`req-...`) | `sendAssistantMessage` `:1011` ← `:847` | 3، مهلة 120 ث |
| إرسال ببث SSE | POST | `conversations/{c}/messages/stream` | `requestId` نفسه | `streamAssistantMessage` `:1036` ← `:846` | 0 ثم استرداد بلا بث |
| إعادة توليد | POST | `messages/{m}/regenerate` | `requestId` (`regen-...`) | `regenerateAssistantMessage` `:1048` ← `:906` | 3، مهلة 120 ث |
| إعادة توليد ببث | POST | `messages/{m}/regenerate/stream` | `requestId` نفسه | `streamRegenerateAssistantMessage` `:1071` ← `:899` | 0 ثم استرداد |
| تقييم رد | POST | `messages/{m}/feedback` | `fb-<hash>` | `submitAssistantFeedback` `:1090` ← `:1378` | 3 |
| أسئلة مقترحة | GET | `suggestions` | `language`، `source`، `conversationId` | `getAssistantSuggestions` `:1115` ← `:1428` | 3 |
| حالة طلب | GET | `requests/{requestId}` | — | `getAssistantRequest` `:1153` ← `:1141` | 3 |
| إلغاء طلب | POST | `requests/{requestId}/cancel` | `requestId` في الجسم | `cancelAssistantRequest` `:1170` ← `:750` | 3 |

### الغلاف والترقيم والمهل

**الغلاف.** `HealthBackendApi._interpret` (`lib/services/health_backend_api.dart:1647`) يقبل النجاح فقط حين يكون الرد 2xx وفيه `status` = القيمة المنطقية `true` ومفتاح `data`. يُقبل أيضاً 204 بجسم فارغ. الخطأ: `{"status": false, "messages": [{"code": "...", "message": "..."}]}`، وتُقرأ بدائل `msg` و`message` و`error` و`code` في الجذر.

الصرامة تختلف بين العملاء:

| العميل | شرط النجاح |
|---|---|
| `HealthBackendApi` | `status == true` و`data` موجود |
| `HttpVehicleManagementApi` | `status == true` و`data` كائن (`lib/services/vehicle_management_api.dart:263`) |
| `RemoteHealthRecordRepository` (وضع `strict` أو `requireSuccessEnvelope`) | `status == true` و`data` موجود |
| `RemoteHealthRecordRepository` (غير ذلك) | أي 2xx ليس فيه `status: false`، حتى بلا غلاف |
| `DtcAnalysisService` | كائن فيه `faults` أو `success`، مباشرة أو داخل `data` |

**الترقيم.** `limit`/`offset`. الحد المقبول محلياً 1–500 (`_requirePaging` `:1812`)، و1–100 للمركبات. القائمة تُقبل كمصفوفة عارية أو داخل `results`/`items`/`records`، والعدد من `totalCount`/`total_count`/`total`. شاشة سجل التشخيص لا تقرأ العدد وتستنتج وجود المزيد من وصول 20 عنصراً بالضبط.

**مشاركة الطلبات.** `_inFlight` (`:156`) يجمع الطلبات المتطابقة الجارية (الطريقة + العنوان + مفتاح التكرار، أو بصمة الجسم) في طلب HTTP واحد.

**إعادة المحاولة.** `_withRetry` (`:1590`): تأخير `1 << retries` ثانية (1 ثم 2). يُحترم `Retry-After` بالثواني حين يزيد عن التأخير، وبحد أعلى 30 ث (`maxRetryAfter` `:154`). تُعاد فقط الطلبات الآمنة للتكرار: GET وPUT وDELETE، وPATCH المعلَّم `idempotent`، وPOST الحامل `Idempotency-Key`. أسوأ زمن لطلب عادي 93 ث (3 × 30 + 3)، ولطلب تحليل 363 ث.

**مفاتيح التكرار.** معرّفات طبيعية في معظمها. `odometerIdempotencyKey` (`:364`) بصمة FNV-1a بطول 32 بت لـ `vehicleId|recordedAt|km|source`. حفظ جلسة الفحص لا يرسل رأس مفتاح، ويعتمد على أن `scan.id` مفتاح upsert لدى الخادم.

### أجسام الطلبات والحقول المقروءة

كل الأوقات ISO-8601 بتوقيت UTC في الحمولات التي تُبنى للخادم. استثناء: `DiagnosticScanSession.toJson` و`MaintenanceRecord.toJson` لا يفرضان UTC.

**تسجيل مركبة.** الجسم: `vin` (مطبّع)، `vehicle_name`، واختيارياً `make`، `model`، `year`. يُقرأ من `data`: `_id` أو `id`، `vin`، `vehicle_name` أو `vehicleName`، `createdAt`، `updatedAt`، `make`، `model`، `year`، `specs`. التحقق المحلي: VIN يطابق `^[A-HJ-NPR-Z0-9]{17}$`، والاسم غير فارغ. 409 يعني VIN مكرراً.

**البحث.** VIN كامل صالح يُرسل في `vin`، وغيره في `search`. يُقرأ `results[]` و`totalCount`. لا حد أدنى لطول نص البحث: حرف واحد يكفي.

**المواصفات.** `{"specs": {...}}` بحقول `VehicleSpecs.toJson` (`lib/models/vehicle_specs.dart:159`): `manufacturerId`، `modelId`، `generationId`، `generation`، `trim`، `engineId`، `engineCode`، `displacementL`، `cylinders`، `powerKw`، `fuelType`، `transmission`، `bodyType`، `driveType`، `productionMarket`، `customManufacturer`، `customModel`، `source`، `vinDecodeSources`، `catalogVersion`، `updatedAt`. لا يُقرأ من الرد شيء، لكن يلزم أن يكون `data` كائناً.

**شرح الأكواد.** الأساس `{"codes": [...]}`. ومع السياق (`lib/models/dtc_analysis_context.dart:107`): `schemaVersion` = 2، `responseStyle` = `concise`، `language`، `vehicleId`، `trigger` (`manual` أو `comprehensive_scan` أو `automatic_monitoring`)، `vehicle` (الماركة والموديل والسنة والمحرك والوقود والناقل والعداد)، `observations`، `freezeFrames`، `liveReadings` (12 كحد أقصى)، `history`. لا يحتوي VIN. سلوك التراجع: عند 413 يُعاد الطلب بلا `freezeFrames`/`history`/`liveReadings` ثم بالأكواد وحدها؛ وعند 400/422 يُعاد بالأكواد وحدها ويُحفظ العلم `_contextRejected` لبقية عمر الخدمة. الأكواد غير الصالحة الصيغة لا تُرسل وتعود كمدخل فاشل محلي. يُقرأ من الرد: `success`، `status`، `title`، `description`، `totalFaults`، `codes`، `vehicleId`، `relatedFaults`، ولكل عنصر في `faults`: الحقول القديمة (`code`، `success`، `error`، `category`، `type`، `nameEn`، `title`، `description`، `system`، `meaning`، `severity`، `severityPercentage`، `severityExplanation`، `possibleCauses`، `possibleSymptoms`، `diagnosticSteps`، `solutions`، `status`، `confidence`) والمختصرة (`observationId`، `module`، `statuses`، `summary`، `severityReason`، `likelyCauses`، `suspectedComponents`، `nextAction`، `repairAction`، `replacementCondition`، `evidenceIds`، `safetyNote`). رد يحمل `vehicleId` لمركبة أخرى يُرفض.

**حفظ جلسة.** `DiagnosticScanSession.toJson` (`lib/models/vehicle_health.dart:860`): `id`، `vehicleId`، `mode`، `startedAt`، `completedAt`، `status`، `readOnly`، `protocol`، `adapterName`، `vin`، `modules`، `rawRecords`، `dtcCodes`، `freezeFrameCodes`، `milOn`، `dtcCount`، `readinessIncomplete`، `unavailable`، `dtcAnalysis`، `dataCoverage`، `notes`، `pendingCodes`، `permanentCodes`، واختيارياً `firmwareVersion`، `odometerKm`، `odometerSource`، `userNotes`، `details`. يضاف `vehicleSnapshot` (`vin`، `vehicle_name`، `make`، `model`، `year`) و`sensorReadings` (`key`، `value`، `unit`، `recordedAt`). لا يُعد الحفظ ناجحاً إلا إن أعاد الخادم `id` و`vehicleId` و`vin` مطابقة.

**إلحاق تحليل.** `{"dtcAnalysis": {...}}` مع `If-Match`. بلا `updatedAt` في السجل لا يُرسل الطلب.

**تحليل متعدد الجلسات.** `buildMultiSessionPayload` (`lib/services/multi_session_aggregator.dart:26`): `schema` = `multi_session_analysis_request.v1`، `requestId`، `vehicleId`، `language`، `vehicle` (يشمل VIN والاسم)، `selection`، `sessions`، `timeline`، `maintenance`، `dtcLifecycle`. الحد 2–20 جلسة. لا تُرسل الردود الخام، وتُرسل `userNotes`. يُقرأ: `analysisId` أو `id`، `status`، `summary`، `overallConfidence`، `relatedFaults`، `rootCauses`، `recurringFaults`، `sensorDegradation`، `repairPriorities`، `recommendedTests`، `futureRisks`، `limitations`، `disclaimer`، `generatedAt`، `sessionIds`، `error` أو `errorMessage`، `partial`. الأقسام الغائبة تُسجَّل وتظهر النتيجة «جزئية». الثقة خارج 0..1 والدرجة خارج 0..100 تصبحان `null`. الحالة المعلّقة تُستطلع بفواصل 3، 6، 12، 20 ث ولمدة 3 دقائق كحد أقصى.

**درجة الصحة.** الطلب: `requestId` واختيارياً `latestScanId`. يُقرأ: `overallScore` أو `score`، `status`، `confidence`، `coverage`، `systems[]` (`system`، `score`، `status`، `confidence`، `coverage`، `supported`، `factors`)، `factors[]`، `recommendations`، `limitations`، `generatedAt`، `basedOnScanId`، `insufficientData`. نقاط السجل: `at` (أو `generatedAt`/`createdAt`/`timestamp`) و`score`.

**خط الأساس.** `BaselineCollectionBatch.toJson` (`lib/models/baseline.dart:403`): `schemaVersion`، `collectionId`، `vehicleId`، `windowStartedAt`، `generatedAt`، `collectedFrom`، `collectedTo`، `odometerKm`، `odometerSource`، `odometerRecordedAt`، `aggregates`، `faultContextAggregates`، عدادات الاستبعاد، `acceptedSampleCount`، `activeFaultCodes`، `faultCodesSeenInWindow`، `localCompleteness`، `localStatus`، `collectionTargets`. يُقرأ: `vehicleId`، `baselineVersion`، `status`، `completeness`، `confidence`، `updatedAt`، `deviations`، `recommendations`، `repairComparison`.

**خطة الصيانة.** `schema` = `maintenance_plan.v1`، `vehicleId`، `generatedAt`، `items[]`، `odometerHistory[]` (`lib/services/maintenance_center_controller.dart:530`). عند القراءة يُستعمل `odometerHistory` فقط: بنود الخطة المحفوظة على الخادم **لا تُستورد أبداً**.

**العداد.** الجسم `km`، `source` (`ecu`/`manual`/`estimated`)، `recordedAt`، `note`. يُقرأ `warning` (مثل `ODOMETER_DECREASED`). قراءة القيمة: `km`، `source`، `reference`، `accumulatedKm`، `appliedTripIds`، `version` (إلزامي)، `updatedAt`.

**الرحلة.** `TripSummary.toBackendPayload` (`lib/models/trip.dart:370`) بصيغة snake_case: `schema`، `trip_id`، `vehicle_id`، `started_at`، `ended_at`، `end_reason`، `duration_s`، `completeness`، `completeness_reasons`، `distance`، `speed`، `time`، `coolant`، `fuel`، `data_quality`، `dtc_codes`، `abnormal_readings`، `condition_seconds`، `odometer`، `gps`. الحقل `gps` يحمل `available` و`note` و`source` و`point_count` و`gap_count` فقط، **بلا إحداثيات**. عند الجلب يُقرأ: `trip_id`، `vehicle_id`، `started_at`، `ended_at` (أو `duration_s`)، `distance.km`، `completeness`، `completeness_reasons`، `received_at`، `deleted`.

**التسجيل الحي.** `id` و`recordingId`، `vehicleId`، `startedAt`، `endedAt`، `sampleCount`، `firmware`، `summary` (أدنى وأعلى ومتوسط لكل حساس)، `samples` (مخفّضة إلى 600)، `downsampleStep`.

**التنبيهات.** الإرسال `VehicleNotification.toJson` (`lib/models/vehicle_notification.dart:506`): `id`، `vehicleId`، `type`، `severity`، `title`، `body`، `createdAt`، `read`، `dedupeKey`، `origin`، واختيارياً الرابط والكود والقيمة والعداد وأوقات الإقرار والحل و`anomaly`. الحالات: `{"updates": [{"id", "read", "acknowledgedAt", "resolvedAt"}]}`.

**التفضيلات والحدود.** التفضيلات: `enabledTypes`، `autoDtcScan`، `sensorMonitoring`، `backgroundMonitoring`، `delivery`، `updatedAt`. الحدود: الإرسال `userThresholds` و`updatedAt`؛ والقراءة `manufacturerThresholds` (أو `thresholds`)، `aiSuggested`، `userThresholds`. القيم خارج `AlertThresholds.ranges` (`lib/services/local_alert_rules.dart:134`) أو بترتيب متناقض تُهمل. اقتراح النموذج مقيّد بهوامش أمان صغيرة (`fromAiSuggestion`) ولا يمس حدود الوقود.

**الشذوذ.** `SensorAnomalyRecord.toJson` (`lib/models/sensor_anomaly.dart:324`): حلقة واحدة بملخص أدنى/أعلى/متوسط، لا قراءات منفردة.

**الصورة.** multipart: الحقل `image` (JPEG باسم `vehicle.jpg`) والحقل `sha256`، بحد 2 ميغابايت. يُقرأ: `vehicleId` (إلزامي ومطابق)، `source` (`custom` أو `default`)، `customImageUrl` (HTTPS فقط)، `version`، `sha256`، `contentType`، `sizeBytes`، `width`، `height`، `updatedAt`، `urlExpiresAt`.

**المساعد.** الجسم من `AssistantMessageRequest._buildBody` (`lib/models/ai_assistant.dart:1558`): `vehicleId`، `conversationId`، `requestId`، `message` (حتى 4000 حرف)، `language` (`ar`/`en`)، `responseMode`، `context` (معرّفات السجلات المرفقة، و`localRecords` للسجلات غير المؤكدة على الخادم)، `liveData`. الحد 20 مرفقاً. أحداث البث: `ack`، `status`، `delta`، `message`، `error`، `done`، والسطر الذي يبدأ بـ `:` نبضة تُهمل. كل رد يُتحقق من مطابقته للمركبة والمحادثة، وإلا رُفض بالرمز `CONTEXT_MISMATCH`. بعد انقطاع البث يعاد الإرسال بلا بث بالمعرّف نفسه، ثم استطلاع بفواصل 2، 3، 5، 8 ث لمدة دقيقتين. سقف البث الكلي 3 دقائق.

### تصنيف الأخطاء

`HealthApiException` (`lib/services/health_backend_api.dart:58`) يحمل `message` العربية و`kind` و`statusCode` و`retryable` و`code` و`serverMessages`:

| `HealthApiErrorKind` | متى | يُعاد داخل الطلب | أثره في الصندوق |
|---|---|---|---|
| `endpointUnavailable` | 404 و405 و501 | لا | تأجيل 24 ساعة |
| — (`isResourceNotFound`) | 404 مع `NOT_FOUND` أو `VEHICLE_NOT_FOUND` | لا | قائمة الفاشلة |
| `network` | استثناء الشبكة أو TLS | نعم | تأجيل أُسّي وإيقاف الدورة |
| `timeout` | انتهاء المهلة أو 408 | نعم | تأجيل أُسّي وإيقاف الدورة |
| `server` | 429 و5xx | نعم | تأجيل أُسّي وإكمال البقية |
| `validation` | بقية 4xx، أو 2xx مع `status: false`، أو رفض محلي | لا | قائمة الفاشلة |
| `unauthorized` | 401 و403 | لا | تأجيل أُسّي بلا نهاية |
| `invalidResponse` | 2xx بلا غلاف صحيح أو برد لا يطابق الطلب | لا | تأجيل أُسّي |

رموز يقرأها الكود صراحة: `NOT_FOUND`، `VEHICLE_NOT_FOUND`، `TRIP_DELETED` (مع 409)، `ANALYSIS_TIMEOUT`، `ANALYSIS_UNAVAILABLE`، `PAYLOAD_TOO_LARGE`. رموز ينشئها التطبيق: `HTTPS_REQUIRED`، `CONTEXT_MISMATCH`، `INVALID_STREAM_EVENT`، `STREAM_IDLE_TIMEOUT`، `STREAM_INTERRUPTED`، `STREAM_INCOMPLETE`، `ANALYSIS_FAILED`.

الاستثناءات الأخرى:

| الصنف | الملف | الحقول والتمييز |
|---|---|---|
| `HealthRepositoryException` | `lib/data/health_record_repository.dart:4` | `message`، `statusCode`؛ بلا رمز حالة عند المهلة أو انقطاع الشبكة |
| `VehicleApiException` | `lib/services/vehicle_management_api.dart:12` | `statusCode`، `messages`، `isConflict`، `isNotFound`، `isValidationError` |
| `DtcAnalysisException` | `lib/services/dtc_analysis_service.dart:40` | `kind`: `unavailable`، `timeout`، `busy`، `rejected`، `payloadTooLarge`، `network`، `invalidResponse`، `otherVehicle`، `server`؛ ونصها آمن للعرض |
| `VehicleCatalogOnlineException` | `lib/services/vehicle_catalog.dart:12` | رسالة فقط |
| `VehicleImageException` | `lib/services/vehicle_image_processing.dart:17` | رسالة تحقق من الصورة |

### الخدمات الخارجية

| المضيف | النوع | الغرض | ما يُرسل | متى | التخزين المؤقت |
|---|---|---|---|---|---|
| `vpic.nhtsa.dot.gov` (`/api/vehicles/DecodeVinValues/{vin}`) | خدمة حكومية أمريكية عامة | الموديل والمحرك من VIN | **VIN كاملاً** داخل المسار | تلقائياً عند اكتمال VIN يبدأ بـ 1–5، وبزر لغيره (`lib/screens/home_screen.dart:626`) | `vin_decode_nhtsa_v1:<VIN>`: 180 يوماً، و7 أيام لعدم وجود بيانات، 30 رقماً |
| `vpic.nhtsa.dot.gov` (`GetModelsForMakeYear`) | نفسها | موديلات السوق الأمريكي | الماركة والسنة (3 طلبات متوازية: `car`، `truck`، `mpv`) | بزر (`lib/widgets/vehicle_spec_form.dart:870`) | `vehicle_catalog_nhtsa_models_v1:`: 30 يوماً، 40 مدخلاً |
| `commons.wikimedia.org` (`/w/api.php`) | واجهة بحث وسائط | صورة افتراضية للموديل | الماركة والموديل والسنة والجيل | عند عرض بطاقة مركبة بلا صورة مخصصة | `vehicle_image_lookup_v1:`: 30 يوماً، و3 أيام للغياب، 60 مدخلاً |
| المضيف في `thumburl` | تخزين صور | تنزيل الصورة المصغّرة | عنوان IP فقط | بعد نجاح البحث | ذاكرة Flutter |
| `cdn.jsdelivr.net` | CDN | شعار PNG من `car-logos-dataset@v2.8.0` | معرّف الشركة | عند عرض الشعار أول مرة | `vehicle_logo_v1:` (48 شعاراً)، و`vehicle_logo_miss_v1:` لسبعة أيام |
| `tile.openstreetmap.org` (قابل للتغيير بـ `MAP_TILE_URL`) | خدمة خرائط | خلفية مسار الرحلة | أرقام المربعات، أي المنطقة المعروضة | بعد موافقة صريحة فقط | `street_tiles/` في المجلد المؤقت |

تفاصيل `StreetTileService`: مفتاح الموافقة `trip_route_v1.street_map`؛ 4 طلبات متزامنة؛ 96 مربعاً في الذاكرة و1500 على القرص و1 ميغابايت للمربع؛ إعادة التحقق بـ ETag؛ صلاحية من `max-age` أو 7 أيام؛ وإيقاف 10 دقائق بعد 403 أو 418 أو 429. الهوية المرسلة `DriveScope/0.1.0` (`MAP_USER_AGENT`)، وذكر المصدر ظاهر على الخريطة.

حماية النتائج: صورة Wikimedia تُقبل فقط إن سمّى عنوان الملف الشركة والموديل، وكانت الروابط HTTPS وبيانات المؤلف والرخصة موجودة؛ وإن لم تُذكر السنة أو الجيل توسم «توضيحية». الشعار يُتحقق من توقيع PNG وحجم 256 كيلوبايت.

### كتالوج المركبات

**الكتالوج المضمّن** `assets/vehicle_catalog/catalog.json` (1.65 ميغابايت، الإصدار `2026.12.07`): 157 شركة و1938 موديلاً و2015 جيلاً و280 رمز WMI. لا يحتاج شبكة. يُحلَّل في isolate حين يتجاوز 256 كيلوبايت، وعند فشله يعمل التطبيق بالقائمة القديمة الثابتة (23 شركة) عبر `VehicleCatalog.seed`.
- **النماذج** (`lib/models/vehicle_catalog_data.dart`): `CatalogManufacturer` ← `CatalogModel` ← `CatalogGeneration` ← `CatalogEngine`، و`CatalogWmi` و`CatalogYears`، وتعدادات الوقود والناقل والهيكل والدفع والأسواق. `catalogSearchKey` يوحّد الحروف والتشكيل والأرقام العربية.
- **أداة البناء** `tool/vehicle_catalog/build_catalog.dart`: تقرأ 8 ملفات `.vdsl` من `source/`، وتتحقق من الشعارات والرموز وتداخل السنوات، وتكتب ملف الأصل. الأمر `dart run tool/vehicle_catalog/build_catalog.dart`، و`--check` للتحقق فقط. أي خطأ يوقف الكتابة برمز خروج 1. لا اتصال شبكة فيها. الصيغة موثقة في `tool/vehicle_catalog/README.md`.
- **VinDecoder** (`lib/services/vin_decoder.dart`): فك محلي أولاً (WMI، خانة التحقق، سنة الموضع 10، بلد المصنع)، ثم دمج NHTSA. النتيجة اقتراح يراجعه المستخدم، وفشلها لا يمنع التسجيل. `VinDecodeResult` و`VehicleSpecs` في `lib/models/vehicle_specs.dart`.

### صورة المركبة

1. المستخدم يختار صورة (حتى 20 ميغابايت و40 مليون بكسل، JPEG أو PNG أو WebP بحسب التوقيع الفعلي).
2. `processVehicleImage` (`lib/services/vehicle_image_processing.dart:183`) يطبّق الاتجاه والقص 16:9 والتصغير إلى 1280×720، **ويحذف كل بيانات EXIF** ومنها الموقع، ويرمّز JPEG بحد 600 كيلوبايت، ويحسب SHA-256.
3. `VehicleImageRepository.saveCustom` يكتب الملف في `Application Support/vehicle_images` باسم مشتق محلياً، ثم البيانات الوصفية، ثم يضيف طلب رفع إلى الصندوق. الحمولة تحمل `op` و`sha256` فقط، لا البايتات.
4. الرفع يُرفض إن أكد الخادم بصمة مختلفة. عند 404 تصبح الحالة `localOnly`.
5. عند اختيار مركبة، وبحد أقصى مرة كل 6 ساعات، `refreshFromServer` يجلب صورة رُفعت من جهاز آخر ويتحقق من النوع والأبعاد والبصمة قبل حفظها. لا تُلمس صورة محلية تنتظر الرفع.

`downloadVehicleImage` يرسل رأس التفويض فقط إن طابق المضيف مضيف الخادم، ويرفض غير HTTPS وما يتجاوز 4 ميغابايت.

<a id="s12"></a>

## 12. الاتصال بالجهاز وبروتوكول OBD

### ملفات طبقة الاتصال في التطبيق

| الملف | المسؤولية |
|---|---|
| `lib/ble_obd_service.dart` | `BleObdService`: الأذونات، البحث، الاتصال، إعادة الاتصال، المصافحة، الطابور، التأطير، الوسوم، أوامر كشف البروتوكول |
| `lib/obd_protocol.dart` | `ObdCommands`، `ObdErrorKind`، `ObdResponseClassifier`، `ObdParser`، `MilStatus`، `MilReadinessTest`، `ObdProtocolException` |
| `lib/obd_frames.dart` | `ObdFrameParser`، `EcuPayload`، `DtcCodec`، `UdsParser`، `UdsDtc`، `UdsResponse`، `MonitorTestResult` |
| `lib/obd_pid_catalog.dart` | `PidCatalog`، `PidDefinition`، `PidCategory`، `PidTier` |
| `lib/models/protocol_detection.dart` | فك `DET?` و`PROTOS?` و`DETLOG?`، ومراحل الاتصال، وتقرير سجل الكشف |
| `lib/models/diagnostic_scan.dart` | نماذج نتيجة الفحص الشامل وحالات الأنظمة |
| `lib/models/live_value.dart`، `lib/models/live_sample.dart` | `LiveValue` و`LivePoint` للوحة، و`LiveSample` للقطة الدورة الواحدة |
| `lib/services/diagnostic_scan_service.dart` | `DiagnosticScanService`: الفحص الشامل والقراءات المفردة وقراءة PIDs |
| `lib/services/freematics_gnss_service.dart` | `FreematicsGNSSService`: موقع الجهاز عبر BLE |
| `lib/services/sensor_reference.dart` | `referenceRangesFor`: النطاقات المتوقعة للحساس مع مصدر كل نطاق |
| `lib/services/dtc_change_detector.dart` | `DtcSnapshot` و`diffDtcSnapshots`: الفرق بين فحصين |
| `lib/services/dtc_classifier.dart` | `DtcAlertClassifier` و`dtcSystemFor`: تصنيف محلي للأكواد بلا شبكة |
| `lib/controllers/app_controller.dart` و`app_controller_monitoring.dart` | ربط ما سبق بحالة التطبيق والجمع الحي وذاكرة البروتوكول |

### طبقات الاتصال وتوزيع المسؤولية

مسار البيانات: ECU ← المعالج المساعد OBD (مغلق المصدر) ← ESP32 (فيرموير telelogger) ← BLE ← `BleObdService` ← `DiagnosticScanService` و`AppController` ← الواجهات.

| المسؤولية | التطبيق | الفيرموير |
|---|---|---|
| اختيار بروتوكول المركبة وتهيئته | يعرض الحالة، ويطلب إعادة الكشف، ويختار يدوياً، ويقترح بروتوكولاً بـ `PHINT=` | ينفذ الكشف والمهل والتراجع الزمني والحفظ في NVS |
| التوقيت على ناقل المركبة وISO-TP وchecksum | لا شيء | المعالج المساعد |
| قائمة أوضاع OBD المسموحة | لا يفرضها؛ `isCommandSupported` يكتب تحذيراً في السجل فقط (`lib/ble_obd_service.dart:1397`) | يرفض غير المسموح بـ `ERR:DENIED` |
| منع مسح الأكواد أثناء الحركة | يفحص آخر سرعة حية في `clearFaultCodes` | يفحص السرعة المخزنة ويرد `ERR:MOVING` |
| مطابقة الرد بالطلب | الوسوم والطابور | يعيد الوسم مع الرد |
| تجميع رسائل ISO-TP لكل ECU | `ObdFrameParser` عند استخدام `OBDH` | يمرر الأسطر الخام |
| فك القيم والأكواد | كل الفك من البايتات | قيم عشرية جاهزة لأوامر `01xx` القديمة فقط |
| اكتشاف الأعطال الدوري وسجل الصحة | كامل المسؤولية | يحتفظ بذاكرة أكواد بسيطة لأوامر v1 |
| موقع GNSS | يسأل ويصفّي ويخزن | يعيد آخر موقع معروف بلا عمره |

### الأذونات والبحث عن الأجهزة

`requestPermissions()` (`lib/ble_obd_service.dart:479`) تُستدعى عند الإقلاع من `startServices()`، وتُعاد داخل `scan()`.

| المنصة | الأذونات المطلوبة وقت التشغيل | عند الرفض |
|---|---|---|
| Android | `bluetoothScan` و`bluetoothConnect` و`locationWhenInUse` | رفض أحد إذني Bluetooth يرمي `bluetoothPermission`، والرفض الدائم يفتح إعدادات التطبيق. رفض الموقع يكتب تحذيراً فقط |
| iOS | `bluetooth` | يرمي `bluetoothPermission` |

يعلن `AndroidManifest.xml` الإذن `BLUETOOTH_SCAN` مع `neverForLocation`، و`ACCESS_FINE_LOCATION` حتى API 30 فقط. لا توجد `UIBackgroundModes` في `ios/Runner/Info.plist`، فلا مراقبة BLE في خلفية iOS.

خطوات `scan()` (`:593`):

1. يتحقق من الأذونات ومن تشغيل المحوّل (فحص المحوّل على Android فقط).
2. يبث الحالة `scanning` ويفرغ النتائج السابقة.
3. يبحث 10 ثوانٍ، ويهمل كل إشارة أضعف من ‎-85 dBm.
4. يرتب الأجهزة: ما يعلن خدمة `ABF0` أو يحوي اسمه `freematics` أولاً (`isLikelyFreematics`)، ثم الأقوى إشارة.
5. يعود إلى `disconnected` عند الانتهاء، أو `error` عند الفشل.

زر البحث معطل أثناء الاتصال أو الانشغال (`lib/screens/device_management_screen.dart`)، لأن `scan()` نفسها تغيّر الحالة إلى `scanning` دون فحص وجود رابط قائم.

### دورة حياة الاتصال

`ObdConnectionStatus` يصف رابط BLE فقط: `disconnected`، `scanning`، `connecting`، `connected`، `reconnecting`، `error`. أما التواصل مع السيارة فيصفه `VehicleLinkState`: `unknown`، `active`، `noResponse`، `standby`.

```mermaid
stateDiagram-v2
    state "disconnected" as D
    state "scanning" as S
    state "connecting" as C
    state "connected" as K
    state "reconnecting" as R
    state "error" as E
    [*] --> D
    D --> S: "scan()"
    S --> D: "انتهاء المهلة أو stopScan()"
    S --> E: "فشل البحث"
    D --> C: "connect() أو reconnectToLastDevice()"
    S --> C: "connect() يوقف البحث أولاً"
    C --> K: "ABF0 + FFE1 + FFE2 + تفعيل الإشعارات"
    C --> E: "فشل connect()"
    C --> D: "فشل reconnectToLastDevice()"
    K --> K: "مصافحة ثم أوامر"
    K --> R: "انقطاع غير مقصود"
    R --> K: "نجحت محاولة سريعة"
    R --> D: "انتهت 8 محاولات سريعة"
    D --> K: "نجحت محاولة خلفية كل 60 ث"
    K --> E: "أُطفئ البلوتوث"
    R --> E: "أُطفئ البلوتوث"
    E --> R: "عاد البلوتوث فتبدأ محاولة فورية"
    K --> D: "disconnect() من المستخدم"
    R --> D: "disconnect() من المستخدم"
```

خطوات `_establish()` (`lib/ble_obd_service.dart:795`):

1. `device.connect` بمهلة 15 ثانية و`autoConnect: false`.
2. الاشتراك في `connectionState` ثم اكتشاف الخدمات.
3. طلب MTU = 247 على Android. الفشل يُسجَّل ولا يوقف الاتصال. على iOS تُقرأ القيمة الحالية.
4. التحقق من الخدمة `ABF0` وخاصية الكتابة `FFE1` وخاصية الإشعار `FFE2`. غياب أي منها يرمي `firmwareCompatibility`.
5. تفعيل الإشعارات، وبث `connected`، وحفظ الجهاز في `ble_last_device_v1`.
6. المصافحة، ثم بدء استطلاع `STAT?` كل 20 ثانية.

الحالة `connected` تُبث **قبل** المصافحة. لذلك قد تبدأ أول دورة جمع حي بعد إعادة اتصال تلقائية بأوامر v1 البسيطة، لأن `firmwareInfo` لا يزال null. لا يحدث ذلك عند الاتصال اليدوي لأن `_busy` يكون مفعلاً حتى تنتهي المصافحة.

#### المصافحة

`_handshake()` (`:919`) ينتظر 300 ms ثم يرسل بالترتيب، بمهلة 4 ثوانٍ لكل أمر:

| # | الأمر | الأثر |
|---|---|---|
| 1 | `ATE0` | إيقاف الصدى |
| 2 | `ON` | إخراج الجهاز من الاستعداد |
| 3 | `VER?` | يُعاد حتى 5 مرات عند **الصمت** فقط. رد لا يُفك (مثل `ERROR`) يعني فيرموير v1 |
| 4 | `CAP?` | القدرات. يفعّل الوسوم ما لم يكن `TAGS=0` |
| 5 | `STAT?` | حالة الجهاز والمركبة |
| 6 | `PROTOS?` | فقط إن احتوى `CMDS` على `DET?` (فيرموير 5.2.0 فأحدث) |
| 7 | `DET?` | بالشرط نفسه |

إن صمت الجهاز في المحاولات الخمس عومل كفيرموير v1 حتى الاتصال التالي. `FirmwareInfo` يحمل الهوية والقدرات (`supportsObdPassthrough`، `supportsHeaders`، `supportsUds`، `supportsDetection`، `flag()`).

#### مسارات إعادة الاتصال التلقائي

هذا الجزء عُدّل في آخر التزام (`355f251`)، ويغطيه `test/ble_auto_reconnect_test.dart` بعشرة اختبارات على منصة BLE وهمية.

| المُشغّل | السلوك | المرجع |
|---|---|---|
| انقطاع غير مقصود | محاولات بعد 2، 4، 8، 15، 30، 30، 60، 60 ثانية بالحالة `reconnecting` | `_onConnectionState` `:1159`، `_scheduleReconnect` `:1211` |
| انتهاء المحاولات السريعة | محاولة كل 60 ثانية بلا حد، والحالة المعروضة `disconnected` ليبقى البحث متاحاً | `:1223`–`:1241` |
| إطفاء البلوتوث ثم تشغيله | تتوقف المؤقتات، ثم محاولة فورية عند عودته | `_onAdapterState` `:564` |
| سقوط الرابط أثناء المصافحة | يُعامل كانقطاع وتبدأ المحاولات | `:899` |
| عودة التطبيق إلى الواجهة | `retryReconnectNow()` يصفّر العداد ويحاول فوراً | `:1282`، `app_controller_monitoring.dart:197` |
| فشل اتصال يدوي بالجهاز نفسه أثناء الغياب | تستمر المحاولات التلقائية. اختيار جهاز آخر يلغيها | `connect` `:716` |
| بحث أو اتصال جارٍ | تؤجل المحاولة 2 ثانية | `_attemptReconnect` `:1243` |
| إقلاع التطبيق | محاولة **واحدة** بآخر جهاز، بلا متابعة عند الفشل | `reconnectToLastDevice` `:751`، `app_controller.dart:3724` |
| فصل المستخدم | يلغي كل شيء ويوقف المحاولة الجارية | `disconnect` `:1327` |

يمنع `_reconnectGeneration` نتيجة محاولة ملغاة من تغيير الحالة الجديدة. ويمنع `_establishDone` بدء اتصالين معاً. في خلفية Android تبقى الخدمة الأمامية 10 دقائق بعد الانقطاع (`_backgroundGrace`) ثم تتوقف؛ بعدها تعتمد المؤقتات على سماح النظام ببقاء التطبيق.

الانقطاع يُفشل كل الأوامر المعلقة بالنوع `bluetoothConnection` (`_teardownLink` `:1184`)، ويوقف القراءة الحية، وينشر تنبيهاً إن لم يكن الفصل مقصوداً.

### التأطير والوسوم

الطلب: `<command>\r` في كتابة واحدة لا تتجاوز 20 بايتاً (`maxCommandBytes`) مع `\r` والوسم.
- الرد: إطار واحد ينتهي بـ `\r`. الأسطر الداخلية تفصلها `\n`. يجمع `_onBytesReceived` (`:1559`) الإشعارات المجزأة حتى يصل `\r`.
- الوسم: `#<tag>:` حيث الوسم عدّاد بالأساس 36 من 1 إلى 1295 (`1`…`zz`). الرد بوسم مختلف يُهمل ويزيد `stats.staleDiscarded`.
- إن جعل الوسم الطلب أطول من 20 بايتاً أُرسل بلا وسم (`:1484`).
- في وضع v1، بعد مهلة منتهية، ينتظر التطبيق 600 ms قبل الأمر التالي كي يصل الرد المتأخر ويُهمل.
- وصول بايتات بلا `\r` قبل المهلة يُعد `invalidResponse` ولا يُعد نجاحاً.
- إحداثيات GNSS تُستبدل بـ `[location]` في السجل (`redactLocation` `:690`).

### طابور الأوامر والأولويات والمهل

```mermaid
sequenceDiagram
    participant U as "مستدعٍ (شاشة، فحص، مراقبة)"
    participant Q as "الطابور _queue"
    participant P as "_pump / _execute"
    participant D as "الجهاز FFE1/FFE2"
    U->>Q: "sendCommand(cmd, timeout, priority)"
    alt "غير متصل أو أطول من 20 بايتاً"
        Q-->>U: "خطأ فوري"
    else "24 أمراً، أو 6 منخفضة الأولوية"
        Q-->>U: "busy فوري"
    else "مقبول"
        Q->>Q: "إدراج مستقر حسب الأولوية"
        Q->>P: "أمر واحد في كل مرة"
        P->>D: "كتابة الوسم ثم الأمر في FFE1"
        alt "رد بالوسم الصحيح"
            D-->>P: "إشعارات حتى محرف النهاية"
            P->>P: "إحصاءات + _observeVehicleLink"
            P-->>U: "نص الرد"
        else "وسم مختلف"
            D-->>P: "رد متأخر"
            P->>P: "إهمال وزيادة staleDiscarded"
        else "انتهت المهلة"
            P-->>U: "TimeoutException أو invalidResponse"
        end
        P->>Q: "الأمر التالي"
    end
```

| الأولوية | من يستخدمها فعلاً |
|---|---|
| `high` | المصافحة، وأدوات كشف البروتوكول (`DETECT`، `OBDRESET`، `PROTO=`، `PROTOCLR`، `PHINT=`) |
| `normal` | الفحص الشامل، وأوامر المستخدم عبر `executeCommand`، و`PROTOS?`، و`DETLOG?`، وفحص قدرات القراءة الحية |
| `low` | القراءة الحية، والفحص الدوري للأكواد، و`STAT?`، و`DET?`، و`BATT` الحي، وتحديث MIL بعد القراءة، وأوامر GNSS |

المهلة تُحسب من الكتابة لا من دخول الطابور. المهلة الافتراضية 30 ثانية. الأمر الجاري لا يُقاطع مهما كانت أولوية التالي.

**منع التداخل** يتم على ثلاث طبقات:

1. الطابور: أمر واحد قيد التنفيذ دائماً.
2. أعلام المتحكم `_busy` و`_comprehensiveScanning` و`_healthScanning` و`_detectionActionBusy` و`_liveFetching`. دورة القراءة الحية لا تبدأ أثناءها (`_liveTick`، `app_controller.dart:3412`)، و`executeCommand` ينتظر حتى 15 ثانية انتهاء الدورة الجارية.
3. `VehicleMonitor`: مؤقتات أحادية لا تبدأ دورة وأخرى جارية، وتؤجل 5 ثوانٍ عند وجود عملية حصرية.

`runComprehensiveScan` لا ينتظر دورة حية أو فحصاً دورياً بدأ قبله، فقد تتخلل أوامرهما المنخفضة بداية الفحص. التسلسل يبقى مضموناً بالطابور.

### جدول الأوامر كما يستخدمها التطبيق

| الأمر | الغرض | الأولوية | المهلة | المستدعي |
|---|---|---|---|---|
| `ATE0`، `ON`، `VER?`، `CAP?` | المصافحة | high | 4 ث | `_handshake` |
| `STAT?` | حالة الجهاز وECU | low | 4 ث | المصافحة، وكل 20 ث عند فراغ الطابور، وخطوة الفحص 1 |
| `PROTOS?` | البروتوكولات المدعومة | normal | 4 ث | مرة لكل اتصال |
| `DET?` | حالة الكشف | low | 4 ث | كل 2 ث أثناء الكشف أو عرض البطاقة، عند فراغ الطابور |
| `DETLOG?` و`DETLOG? <n>` | سجل الكشف | normal | 5 ث للصفحة، حتى 40 صفحة | `fetchDetectionLog` |
| `DETECT`، `DETECT FULL`، `OBDRESET`، `PROTO=<hex>` أو `AUTO`، `PROTOCLR`، `PHINT=<hex>` | أدوات الاتصال | high | 5 ث | `sendDetectionCommand`، يتبعه `DET?` بعد 600 ms |
| `PROTO?` | بروتوكول الجلسة | normal | 6 ث | الفحص والقراءة الحية |
| `OBDH`/`OBD` `0100`…`01C0` | اكتشاف ECU وPIDs | normal | 10 ث | الفحص، `probeLiveCapabilities` |
| `OBDH`/`OBD` `0101` | MIL والجاهزية | normal | 10 ث | الفحص |
| `OBD 0101` (v1: `0101`) | تحديث MIL بعد قراءة الأكواد | low | 8 ث | `_refreshMilStatus` |
| `OBDH`/`OBD` `03`، `07`، `0A` | الأكواد | normal للمستخدم، low للدوري | 14 ث | الفحص، `readDtcsQuick` |
| `OBDH`/`OBD` `020200`، `02<pid>00` | إطار التجميد | normal | 10 ث | `_readFreezeFrames` |
| `OBD 0600`…، `OBDH 06<mid>` | مراقبات Mode 06 | normal | 10 ث | الفحص، CAN فقط |
| `VIN` | نسخة الجهاز المخزنة | normal | 6 ث في الفحص، 8 ث في فحص v1، 30 ث يدوياً | الفحص، التسجيل |
| `OBD 0902` | VIN من ECU | normal | 10 ث | عند غياب النسخة المخزنة |
| `OBDH 090A` | أسماء ECU | normal | 10 ث | الفحص |
| `OBD 01A6`، `0131`، `014E`، `0130`، `0121` | العداد والمسافات | normal | 10 ث | الفحص (المدعوم فقط)، و`readOdometer` |
| `UDS 7E0 1902FF` … `7E7` | أكواد UDS | normal | 10 ث | الفحص المحسّن |
| `OBD 01<حتى 5 PIDs>` | القراءة الحية المجمعة | low حية، normal في الفحص | 10 ث | `readLiveValues` |
| `BATT` | جهد يقيسه الجهاز | low حية، normal في الفحص | 3 ث حية، 5 ث في الفحص | `_readLiveValuesV2`، الفحص |
| `LAT`، `LNG`، ثم أحد `SAT`/`SPD`/`ALT`/`CRS` | موقع الرحلة | low | 2 ث لكل أمر | `FreematicsGNSSService` |
| `DTCCLR` | طلب مسح الأكواد (Mode 04) | normal | 30 ث | `clearFaultCodes`، والمنفذ اليدوي |
| `010C`، `010D`، `0105` (v1) | القراءة الحية على v1 | low | 3 ث | `_readLiveValuesLegacy` |
| `03` ثم `DTCS?` (v1) | أكواد الجهاز المخزنة | normal أو low | 30 ث يدوي، 14 ث دوري وفي الفحص | `readDtc`، `_monitorReadDtcs`، `_runLegacy` |
| `0100`، `02` (v1) | الفحص الأول على v1 | normal | 6 ث | `_performFirstConnectionScan` |

قائمة `isCommandSupported` تضم أيضاً أوامر لا يرسلها التطبيق تلقائياً، منها `APN=`، `SSID=`، `WPWD=`، `RESET`، `OFF`، `UPTIME`، `RSSI`، `ACC`، `GYRO`، `TEMP`، `FS`، `DTC?`، `DTCS>`. يمكن كتابتها في «المنفذ اليدوي» في الإعدادات.

### أوضاع OBD وخدمات UDS

| الوضع | الحالة في التطبيق | ملاحظة |
|---|---|---|
| 01 | مستخدم | قراءة حية، اكتشاف، MIL |
| 02 | مستخدم على v2 | الإطار رقم 0 فقط |
| 03، 07، 0A | مستخدمة على v2 | مع نسبة الكود إلى ECU عند توفر الرؤوس. على v1 الوضع 03 فقط |
| 04 | غير مباشر عبر `DTCCLR` | الفيرموير يرفض `OBD 04` |
| 05 | غير منفذ في التطبيق | يسمح به الفيرموير |
| 06 | مستخدم، CAN فقط | يقارن القيمة بالحدين دون تحويل الوحدة |
| 08 | غير منفذ عمداً | يرفضه الفيرموير |
| 09 | `02` (VIN) و`0A` (اسم ECU) فقط | لا طلب لـ CAL-ID أو CVN |
| UDS `19 02 FF` | مستخدم اختيارياً | تجريبي، في الجلسة الافتراضية فقط |
| UDS `19 01`، `22` | غير مستخدمة | يسمح بها الفيرموير |

### تصنيف الردود والأخطاء

`ObdResponseClassifier.classify` (`lib/obd_protocol.dart:153`) يعيد null للرد السليم، أو أحد قيم `ObdErrorKind` الست عشرة، ولكل قيمة رسالة عربية في `userMessage`.

| الرد | النوع |
|---|---|
| فارغ، `ERR:FORMAT`، `ERR:EMPTY` | `invalidResponse` |
| `ERR:NO_OBD` | `obdConnection` |
| `ERR:DENIED`، `ERR:MOVING` | `safetyBlocked` |
| `ERR:TIMEOUT`، `UNABLE TO CONNECT`، `BUS ERROR`، `CAN ERROR`، `BUS INIT … ERROR`، `STOPPED` | `ecuCommunication` |
| `ERR:BUSY` | `busy` (يعيد `DiagnosticScanService` المحاولة مرة بعد 600 ms) |
| `ERR:PROTOCOL`، `ERROR`، `?` | `unsupportedCommand` |
| `N/A`، `NO DATA` | `unsupportedPid` |
| نص آخر يحوي `TIMEOUT` | `timeout` |
| أي `ERR:` آخر | `deviceCommunication` |

بعد كل أمر OBD أو UDS يحدّث `_observeVehicleLink` حالة المركبة: رد سليم يعني `active`، و`obdConnection` يعني `noResponse`. الأخطاء الأخرى لا تغيّر الحالة.

`ObdParser.isError` دالة أقدم وأوسع تبحث عن كلمات داخل النص، وما زالت مستخدمة في مسارات v1 وفي واجهة النتائج.

`ObdFrameParser.parse` يدعم CAN بمعرّف 11-bit، وCAN بمعرّف 29-bit (`18 DA` و`18 DB`) مع تجميع ISO-TP لكل ECU، وK-Line بحذف 3 بايتات رأس وبايت التدقيق. الرسالة متعددة الإطارات غير المكتملة تُهمل بلا إشعار.

### كشف بروتوكول المركبة وذاكرته

**الاسم التقني:** `DetectionStatus`، `ObdProtocolCatalog`، `VehicleConnectionPhase`. **يتطلب** فيرموير 5.2.0 فأحدث؛ على الأقدم تختفي الأدوات وتُستنتج الحالة من `STAT?` وردود OBD.

آلية العمل:

1. الفيرموير يكشف البروتوكول وحده. التطبيق يقرأ `DET?` بعد الاتصال.
2. يستمر الاستطلاع كل ثانيتين ما دام الكشف جارياً أو بطاقة الاتصال معروضة (`watchDetection` بعدّاد مراقبين).
3. `deriveConnectionPhase` (`lib/models/protocol_detection.dart:627`) يدمج حالة BLE والفيرموير والاستعداد والكشف وECU في إحدى 10 مراحل. Bluetooth وحده لا يُعرض أبداً كاتصال بالمركبة.
4. `selectVehicleProtocol` يقبل فقط ما يعلنه `PROTOS?` بالعلم `M`. البروتوكول التجريبي KW1281 يطلب تأكيداً في الواجهة.

| المعرّف | الرمز | تلقائي | يدوي |
|---|---|---|---|
| `0` | `AUTO` | — | نعم |
| `6`، `7`، `9`، `8` | `CAN11_500`، `CAN29_500`، `CAN11_250`، `CAN29_250` | نعم | نعم |
| `5`، `4`، `3` | `KWP_FAST`، `KWP_5BAUD`، `ISO9141` | نعم | نعم |
| `10` | `KW1281` | لا | تجريبي |
| — | `J1850_PWM`، `J1850_VPW` | غير مدعوم عتادياً | لا |

الأرقام من ترقيم Freematics لا ELM327؛ القيمتان 8 و9 معكوستان بينهما. لذلك يعتمد `sessionBusFromProtoFields` (`:767`) على `BUS` و`BITS`، ثم نص `DP`، ولا يعتمد رقم `DPN` لطول المعرّف إلا للقيمة 6.

**ذاكرة البروتوكول لكل مركبة** (`_syncVehicleProtocol`، `app_controller.dart:3687`): عند تأكيد الاتصال بـ ECU يُحفظ البروتوكول في `vehicle_protocol_map_v1` بمفتاح معرّف المركبة. عند اتصال لاحق بلا جلسة يُرسل `PHINT=` مرة واحدة لكل مركبة واتصال، بشرط ألا يكون هناك كشف جارٍ أو اختيار يدوي، وألا يعرف الجهاز البروتوكول نفسه، وأن يكون من مرشحي الكشف التلقائي. `PROTOCLR` يمسح الذاكرتين.

**سجل الكشف:** `buildDetectionLogReport` ينتج نصاً للتصدير بلا VIN أو موقع، ويُخفي `maskDeviceId` معرّف الجهاز عدا آخر جزأين. السجل في ذاكرة الجهاز المؤقتة (24 سطراً) ويضيع عند إعادة تشغيله.

**الاختبارات:** `test/protocol_detection_test.dart`، `test/vehicle_connection_tools_test.dart`، `test/vehicle_connection_card_test.dart`.

### اكتشاف PIDs وكتالوجها

الاكتشاف يقرأ `0100` ثم `0120` حتى `01C0`، ويتوقف عندما لا تعلن أي ECU دعم النطاق التالي. الفحص الشامل يفعل ذلك بالرؤوس لكل ECU. القراءة الحية تستخدم `OBD` بلا رؤوس وتجمع نتائج كل الوحدات. PID غير معلن لا يُطلب أبداً.

`PidCatalog` يعرّف **54** قراءة في الوضع 01، منها **32** بمفتاح موحد من `HealthSensorKeys`؛ البقية مفتاحها `pid_XX`. كل تعريف يحمل الوحدة وعدد البايتات والصيغة والمجال الفيزيائي، ويعيد `tryDecode` القيمة null إن نقصت البايتات أو خرجت القيمة عن المجال.

| المجموعة | العدد | | المجموعة | العدد |
|---|---|---|---|---|
| القيادة | 14 | | الحرارة | 4 |
| الوقود والمحرك | 14 | | الهواء والضغط | 3 |
| الانبعاثات | 10 | | الكهرباء | 1 |
| المسافات والأزمنة | 7 | | الهجين | 1 |

الفئة `status` معرّفة بلا أي قراءة. في الجدول: `A` أول بايت، و`W` = ‏A×256+B. السهم في عمود الفئة يعني أن الجمع الحي يرفع فئة الكتالوج.

| PID | المفتاح | الاسم | المجموعة | الوحدة | بايتات | الصيغة | المجال | الفئة |
|---|---|---|---|---|---|---|---|---|
| `04` | `engine_load_pct` | حمل المحرك المحسوب | القيادة | % | 1 | A×100/255 | 0…100 | fast |
| `05` | `coolant_c` | حرارة سائل التبريد | الحرارة | °C | 1 | A−40 | -40…215 | medium→fast |
| `06` | `stft_pct` | تعديل وقود قصير المدى (STFT) | الوقود والمحرك | % | 1 | (A−128)×100/128 | -100…100 | medium |
| `07` | `ltft_pct` | تعديل وقود طويل المدى (LTFT) | الوقود والمحرك | % | 1 | (A−128)×100/128 | -100…100 | medium |
| `08` | `stft_b2_pct` | تعديل وقود قصير المدى (Bank 2) | الوقود والمحرك | % | 1 | (A−128)×100/128 | -100…100 | medium |
| `09` | `ltft_b2_pct` | تعديل وقود طويل المدى (Bank 2) | الوقود والمحرك | % | 1 | (A−128)×100/128 | -100…100 | medium |
| `0A` | `fuel_pressure_kpa` | ضغط الوقود | الوقود والمحرك | kPa | 1 | A × 3 | 0…765 | slow→medium |
| `0B` | `map_kpa` | ضغط السحب المطلق | الهواء والضغط | kPa | 1 | A | 0…255 | medium |
| `0C` | `rpm` | دوران المحرك | القيادة | RPM | 2 | W / 4 | 0…16383.75 | fast |
| `0D` | `speed_kph` | سرعة المركبة | القيادة | km/h | 1 | A | 0…255 | fast |
| `0E` | `timing_advance_deg` | زمن الإشعال المتقدم | الوقود والمحرك | ° | 1 | A / 2−64 | -64…63.5 | medium |
| `0F` | `intake_air_c` | حرارة هواء السحب | الحرارة | °C | 1 | A−40 | -40…215 | medium |
| `10` | `maf_gps` | معدل تدفق الهواء (MAF) | الهواء والضغط | g/s | 2 | W / 100 | 0…655.35 | medium |
| `11` | `throttle_pct` | موضع الخانق | القيادة | % | 1 | A×100/255 | 0…100 | fast |
| `14` | `o2_b1s1_v` | جهد حساس الأكسجين (B1S1) | الانبعاثات | V | 2 | A / 200 | 0…1.275 | slow |
| `15` | `pid_15` | جهد حساس الأكسجين (B1S2) | الانبعاثات | V | 2 | A / 200 | 0…1.275 | slow |
| `1F` | `runtime_s` | مدة تشغيل المحرك | المسافات والأزمنة | ث | 2 | W | 0…65535 | slow |
| `21` | `pid_21` | المسافة بعمل مصباح العطل | المسافات والأزمنة | km | 2 | W | 0…65535 | once |
| `22` | `pid_22` | ضغط مجرى الوقود (نسبةً للمشعب) | الوقود والمحرك | kPa | 2 | W × 0.079 | 0…5178 | slow |
| `23` | `fuel_rail_pressure_kpa` | ضغط مجرى الوقود | الوقود والمحرك | kPa | 2 | W × 10 | 0…655350 | slow→medium |
| `2C` | `commanded_egr_pct` | أمر إعادة تدوير العادم (EGR) | الانبعاثات | % | 1 | A×100/255 | 0…100 | slow |
| `2D` | `pid_2D` | خطأ EGR | الانبعاثات | % | 1 | (A−128)×100/128 | -100…100 | slow |
| `2E` | `pid_2E` | أمر تنظيف التبخير (EVAP purge) | الانبعاثات | % | 1 | A×100/255 | 0…100 | slow |
| `2F` | `fuel_level_pct` | مستوى الوقود | الوقود والمحرك | % | 1 | A×100/255 | 0…100 | slow→medium |
| `30` | `pid_30` | دورات الإحماء منذ مسح الأكواد | المسافات والأزمنة | مرة | 1 | A | 0…255 | once |
| `31` | `distance_since_clear_km` | المسافة منذ مسح الأكواد | المسافات والأزمنة | km | 2 | W | 0…65535 | once |
| `32` | `pid_32` | ضغط بخار نظام التبخير | الانبعاثات | Pa | 2 | W موقّع / 4 | -8192…8192 | slow |
| `33` | `baro_kpa` | الضغط الجوي (البارومتر) | الهواء والضغط | kPa | 1 | A | 0…255 | slow→medium |
| `3C` | `catalyst_b1s1_c` | حرارة المحفّز (B1S1) | الانبعاثات | °C | 2 | W / 10−40 | -40…6513.5 | slow |
| `3D` | `pid_3D` | حرارة المحفّز (B2S1) | الانبعاثات | °C | 2 | W / 10−40 | -40…6513.5 | slow |
| `3E` | `pid_3E` | حرارة المحفّز (B1S2) | الانبعاثات | °C | 2 | W / 10−40 | -40…6513.5 | slow |
| `3F` | `pid_3F` | حرارة المحفّز (B2S2) | الانبعاثات | °C | 2 | W / 10−40 | -40…6513.5 | slow |
| `42` | `control_voltage_v` | جهد وحدة التحكم | الكهرباء | V | 2 | W / 1000 | 0…65.535 | medium→fast |
| `43` | `absolute_load_pct` | الحمل المطلق | القيادة | % | 2 | W × 100 / 255 | 0…25700 | slow |
| `44` | `lambda` | نسبة الهواء/الوقود المكافئة المطلوبة (λ) | الوقود والمحرك | λ | 2 | W × 2 / 65536 | 0…2 | medium |
| `45` | `pid_45` | موضع الخانق النسبي | القيادة | % | 1 | A×100/255 | 0…100 | slow |
| `46` | `ambient_air_c` | حرارة الهواء الخارجي | الحرارة | °C | 1 | A−40 | -40…215 | slow→medium |
| `47` | `pid_47` | موضع الخانق المطلق B | القيادة | % | 1 | A×100/255 | 0…100 | slow |
| `49` | `accel_pedal_pct` | موضع دواسة الوقود (D) | القيادة | % | 1 | A×100/255 | 0…100 | medium |
| `4A` | `pid_4A` | موضع دواسة الوقود (E) | القيادة | % | 1 | A×100/255 | 0…100 | slow |
| `4C` | `pid_4C` | أمر مشغّل الخانق | القيادة | % | 1 | A×100/255 | 0…100 | slow |
| `4D` | `pid_4D` | زمن التشغيل بمصباح العطل | المسافات والأزمنة | دقيقة | 2 | W | 0…65535 | once |
| `4E` | `pid_4E` | الزمن منذ مسح الأكواد | المسافات والأزمنة | دقيقة | 2 | W | 0…65535 | once |
| `52` | `pid_52` | نسبة الإيثانول في الوقود | الوقود والمحرك | % | 1 | A×100/255 | 0…100 | once |
| `59` | `pid_59` | ضغط مجرى الوقود المطلق | الوقود والمحرك | kPa | 2 | W × 10 | 0…655350 | slow |
| `5A` | `pid_5A` | دعسة الوقود النسبية | القيادة | % | 1 | A×100/255 | 0…100 | slow |
| `5B` | `hybrid_battery_pct` | شحن بطارية الهجين المتبقي | الهجين | % | 1 | A×100/255 | 0…100 | slow |
| `5C` | `oil_temp_c` | حرارة زيت المحرك | الحرارة | °C | 1 | A−40 | -40…210 | slow→fast |
| `5D` | `pid_5D` | توقيت حقن الوقود | الوقود والمحرك | ° | 2 | W / 128−210 | -210…301.992 | slow |
| `5E` | `fuel_rate_lph` | معدل استهلاك الوقود | الوقود والمحرك | L/h | 2 | W / 20 | 0…3276.75 | medium |
| `61` | `pid_61` | عزم السائق المطلوب | القيادة | % | 1 | A−125 | -125…130 | slow |
| `62` | `engine_torque_pct` | عزم المحرك الفعلي | القيادة | % | 1 | A−125 | -125…130 | slow |
| `63` | `pid_63` | العزم المرجعي للمحرك | القيادة | Nm | 2 | W | 0…65535 | once |
| `A6` | `odometer_km` | عداد المسافة (ECU) | المسافات والأزمنة | km | 4 | (A·2²⁴+B·2¹⁶+C·2⁸+D)/10 | 0…429496729.5 | once |

قراءات خارج الكتالوج لكنها مفسّرة في `parsePid`: ‏`00` (الأوامر المدعومة)، `01` (MIL)، `02` (كود إطار التجميد)، `03` (حالة نظام الوقود)، `13` (حساسات الأكسجين الموجودة).

غير مغطى: حساسات الأكسجين `16`–`1B`، والحساسات واسعة النطاق `24`–`2B` و`34`–`3B`، وقراءات الديزل والتوربو فوق `63` عدا `A6`. PID مدعوم في السيارة وغير موجود في الكتالوج لا يظهر في القراءة الحية.

### القراءة الحية

**الاسم التقني:** `_liveTick`، `_readLiveValuesV2`، `VehicleMonitor`. **المُشغّل:** تلقائي، لا يحتاج شاشة مفتوحة.

شروط العمل: اتصال BLE، ومركبة مسجّلة بمعرّف وVIN صالحين، وسنة صنع 2006 فأحدث إن اختيرت سنة، وعدم تعارض VIN، والتفضيل `sensorMonitoring` مفعّل (الافتراضي نعم)، وألا تكون حالة المركبة `noResponse` أو `standby`.

| الظرف | الفترة في الواجهة | الفترة في الخلفية |
|---|---|---|
| v2 وCAN | 2 ث | 5 ث |
| v2 وغير CAN | 4 ث | 8 ث |
| v1 | 5 ث | 10 ث |

الفترة تُحسب من **نهاية** الدورة إلى بداية التالية (`lib/services/vehicle_monitor.dart:306`)، فالزمن الفعلي أطول بمدة القراءة.

| الفئة | متى تُقرأ | القراءات الفعلية |
|---|---|---|
| `fast` | كل دورة | `04`، `05`، `0C`، `0D`، `11`، `42`، `5C` |
| `medium` | كل 3 دورات | `06`–`09`، `0A`، `0B`، `0E`، `0F`، `10`، `23`، `2F`، `33`، `44`، `46`، `49`، `5E` |
| `slow` | كل 10 دورات | بقية الكتالوج |
| `once` | الدورة 0 فقط | `21`، `30`، `31`، `4D`، `4E`، `52`، `63`، `A6` |
| مفضلة | كل دورتين على الأقل | ما يختاره المستخدم (`live_favorites_v1`) |

خطوات الدورة على v2:

1. إن لم تُعرف PIDs بعد: `PROTO?` ثم خرائط الدعم. عند الفشل تُعاد المحاولة بعد 15 ثانية.
2. اختيار القراءات المستحقة، وتجميع 5 منها في الطلب على CAN، أو طلب مفرد لكل قراءة على غيره.
3. قراءة `BATT` كل دورتين.
4. PID معلن لا يرد 5 مرات متتالية يؤجل 5 دقائق، ثم تزيد المدة 5 دقائق حتى 30 دقيقة.
5. `_ingestLiveValues` يوزع القيم: اللوحة، وسلسلة الصحة (قراءة كل 30 ثانية على الأكثر لكل مفتاح)، والتسجيل، والتنبيهات، والرحلات، وخط الأساس، والعداد.
6. قراءة الموقع إن كانت هناك رحلة جارية.

ثلاث دورات بلا أي قيمة من ECU تجعل `ecuCommunicating = false`؛ جهد الجهاز وحده لا يُحسب. القيمة المحسوبة الوحيدة هي `boost_kpa` (ضغط المشعب ناقص البارومتر) ومصدرها `calculated`.

`LiveValue` يحتفظ بالحد الأدنى والأعلى والمتوسط وآخر 300 نقطة. القيمة تُعد «قديمة» بعد 12 ثانية (`liveStaleAfter`). التسجيل يحتفظ بحد أقصى 7200 عينة، ويحفظ آخر 20 تسجيلاً في `live_recordings_v1.<vehicleId>` مع نحو 600 عينة مخفضة لكل تسجيل، ويرسلها إلى صندوق الإرسال.

**النطاقات المتوقعة** (`referenceRangesFor`): حدود التنبيه الفعالة لحرارة التبريد والزيت والجهد والوقود والدوران، و±10٪ لتعديلات الوقود، ونطاقات الخادم المقترحة بالذكاء الاصطناعي، وخط الأساس (المتوسط ± انحرافين معياريين عند 30 قراءة فأكثر). كل نطاق يحمل مصدره.

**الاختبارات:** `test/automatic_live_data_test.dart`، `test/vehicle_monitor_test.dart`، `test/live_data_screen_test.dart`.

### الفحص الشامل

**الاسم التقني:** `DiagnosticScanService.run` عبر `AppController.runComprehensiveScan` (`app_controller.dart:4084`). **المُشغّل:** زر الشاشة `DiagnosticScannerScreen`، أو الفحص الأول التلقائي بعد أول اتصال بالمركبة على v2 (مرة لكل مركبة). قراءة فقط.

```mermaid
flowchart TD
    A["runComprehensiveScan"] --> B{"مركبة مسجّلة ومتصلة؟"}
    B -- "لا" --> X["رسالة خطأ"]
    B -- "نعم" --> C{"فيرموير v2؟"}
    C -- "لا" --> L["مسار v1 المحدود: VIN، 0101، 03/DTCS?، 5 حساسات، BATT"]
    C -- "نعم" --> S1["1: STAT?"]
    S1 -- "OBD=0" --> F["نتيجة failed"]
    S1 --> S2["2: PROTO?"]
    S2 --> S3["3: 0100..01C0 اكتشاف ECU وPIDs"]
    S3 -- "لا ECU" --> F
    S3 --> S4["4: 0101 MIL والجاهزية"]
    S4 --> S5["5-7: 03 ثم 07 ثم 0A"]
    S5 --> S8["8: إطار التجميد Mode 02"]
    S8 --> S9["9: VIN ثم 0902"]
    S9 --> S10["10: 090A أسماء الوحدات"]
    S10 --> S11["11: A6، 31، 4E، 30، 21"]
    S11 --> S12["12: Mode 06 على CAN"]
    S12 --> S13["13: UDS 19 02 إن طُلب"]
    S13 --> S14["14: لقطة 20 حساساً"]
    S14 --> S15["15: BATT"]
    S15 --> R["classifySystems ثم الحفظ"]
    L --> R
    R --> AI["تحليل الخادم + إرسال قدرات المركبة"]
```

| # | الخطوة (`id`) | التفاصيل |
|---|---|---|
| 1 | `vehicle_link` | `OBD=0` يوقف الفحص. تعذر `STAT?` يُسجل «تم تخطيه» ويستمر |
| 2 | `protocol` | يحدد CAN وطول المعرّف |
| 3 | `ecu_discovery` | يجرب `OBDH`، ويعود إلى `OBD` إن لم تُفك الرؤوس. بلا أي ECU ينتهي الفحص |
| 4 | `mil` | يجمع عدد الأكواد من كل ECU. الجاهزية من `7E8` أو أول وحدة |
| 5–7 | `dtc_stored`، `dtc_pending`، `dtc_permanent` | غياب الرد على 03 يُسجل فشلاً لا «بلا أعطال» |
| 8 | `freeze_frame` | حتى 12 قراءة لكل ECU لديها كود مسبب |
| 9 | `vin` | نسخة الجهاز ثم ECU |
| 10 | `ecu_names` | يتطلب الرؤوس |
| 11 | `distances` | المدعوم فقط. المسافة منذ المسح لا تُعرض أبداً كعداد |
| 12 | `mode06` | حتى 30 مراقباً |
| 13 | `uds` | يتطلب اختيار المستخدم وCAN 11-bit والرؤوس، وللوحدات المكتشفة `7E8`–`7EF` فقط |
| 14 | `live_snapshot` | القائمة `priorityPids` |
| 15 | `adapter_voltage` | جهد الجهاز، منفصل عن جهد ECU (`42`) |

بعد الانتهاء: يتحقق المتحكم من VIN ولا يحفظ عند التعارض، ويسجل العداد، ويحدّث الأكواد المعروضة، ويحفظ الجلسة بكل خطواتها، ويرسل الأكواد للتحليل، ويضيف `capabilities` إلى صندوق الإرسال. أي خطوة فاشلة أو إلغاء يجعل النتيجة `partial`.

**تصنيف الأنظمة** (`classifySystems`، `lib/services/diagnostic_scan_service.dart:1217`): 15 نظاماً بست حالات. لا يُعلن نظام سليماً إلا إن كان مشمولاً بـ OBD-II العام وقُرئت أكواده. على v1 تتحول «لا أعطال» إلى «يتطلب فحصاً».

**الاختبارات:** `test/diagnostic_scan_service_test.dart`، `test/app_controller_v2_test.dart`، `test/diagnostic_scanner_screen_test.dart`. لا يوجد اختبار لإلغاء الفحص.

### نموذج حالات الأعطال

| `DtcState` | المصدر | الرتبة |
|---|---|---|
| `permanent` | الوضع 0A | 4 |
| `confirmed` | UDS، البت `0x08` | 3 |
| `stored` | الوضع 03 | 3 |
| `pending` | الوضع 07، أو UDS البت `0x04` | 2 |
| `historical` | UDS بلا تأكيد أو تعليق | 1 |
| `intermittent`، `unknown` | لا ينتجهما مسار القراءة هنا | 1 |

- الكود الواحد قد يظهر بعدة حالات ومن عدة وحدات؛ `DtcSnapshot.strongestStates` يأخذ الأقوى.
- الفحص الدوري يقرأ 03 و07 و0A كل 60 ثانية (أول مرة بعد 15 ثانية) بأولوية منخفضة، ويقارن باللقطة المحفوظة. تُحفظ جلسة جديدة فقط عند ظهور كود أو اختفائه أو تغيّر رتبته.
- `DtcAlertClassifier.assess` يعطي الإلحاح فوراً بلا شبكة: الحرج هو `P0217` و`P0218` و`P0524`. الكود المعلّق ينزل درجة. الأكواد غير المعروفة تأخذ قاعدة حسب الحرف الأول بلا وصف مختلق.
- `isManufacturerSpecificDtc` يمنع عرض وصف عام لأكواد الشركة. `kDtcSensorConditions` يربط 23 كوداً بحالات حساسات لمنع تنبيهين للحدث نفسه.

**إطار التجميد:** `020200` يحدد الكود المسبب لكل ECU، ثم خريطة PIDs المدعومة في الإطار (`00`–`40`)، ثم القيم بصيغ الكتالوج نفسها. على v1 يرفض `readDtcFreezeFrame` القراءة لأن الأمر `02` هناك نسخة من أكواد الوضع 03.

**Mode 06:** سجلات من 9 بايتات: MID، TID، معرّف الوحدة، القيمة، الأدنى، الأعلى. النجاح = القيمة بين الحدين. القيم موقّعة عندما يكون معرّف الوحدة `0x80` فأعلى.

**المسح:** `clearFaultCodes` يرفض عند سرعة حية أكبر من صفر، ويسجل حدث المسح في سجل الصحة، ولا يحذف التاريخ. شاشتا الأعطال والفحص تطلبان تأكيداً قبله.

### موقع GNSS عبر BLE

**الاسم التقني:** `FreematicsGNSSService`، تستدعيه `TripRouteTrackingService.poll` من دورة القراءة الحية أثناء رحلة فقط، كل 5 ثوانٍ على الأكثر.

1. يرسل `LAT` ثم `LNG`. إن زاد الزمن بينهما على 1.5 ثانية أُهملت القراءة.
2. يرسل أمراً إضافياً واحداً بالتناوب: `SAT`، `SPD`، `ALT`، `CRS`.
3. رد غير رقمي يعني `noFix`، ويُنتظر 15 ثانية قبل السؤال مجدداً.
4. `CAP?` بقيمة `GNSS=0` تجعل الحالة `unsupported` فلا يُسأل الجهاز.

الفيرموير يعيد آخر موقع معروف بلا عمره، لذلك لا تُقبل أول نقطة إلا بعد تغيّر الإحداثيات. تسجيل المسار مفعّل دائماً مع الرحلات (`alwaysOn: true`، `app_controller.dart:275`). الإحداثيات تُخزن في ملف محلي. الاختبار: `test/trip_route_telemetry_test.dart`. الاستقبال الفعلي على الجهاز غير متحقق منه.

### حدود الوصول إلى الأنظمة

| النظام | ما ينفذه التطبيق | ما يلزم لأكثر من ذلك |
|---|---|---|
| المحرك، الوقود، الإشعال، الانبعاثات، التبريد، الكهرباء | مشمولة بـ OBD-II العام | — |
| ناقل الحركة | يُعلن سليماً فقط إن ردت وحدة `7E9` أو حمل اسم وحدة `TCM`/`TRANS`. وإلا «غير مدعوم» ما لم يظهر كود P07xx–P09xx | عناوين وبيانات الشركة الصانعة |
| ABS، SRS، الثبات، التوجيه، الإطارات، الهيكل، الشبكة، الهجين | «غير مدعوم» دائماً، إلا إن أبلغت وحدة OBD قياسية بكود ينتمي إليها | عناوين الشركة، وجلسات موسعة، وربما تجاوز بوابة CAN |

العتاد يدعم CAN وK-Line عبر المعالج المساعد. لا دعم عتادياً لـ J1850. الفيرموير يحصر UDS في العناوين `7E0`–`7E7` بلا جلسات أو وصول أمني، فتوسيع التغطية يحتاج تعديل فيرموير وبيانات صانع واختباراً على مركبة.

### مفاتيح التخزين الخاصة بالاتصال والتشخيص

كلها في `SharedPreferences`.

| المفتاح | المحتوى |
|---|---|
| `ble_last_device_v1` | معرّف آخر جهاز واسمه |
| `vehicle_protocol_map_v1` | معرّف المركبة ← رقم البروتوكول |
| `device_vehicle_map_v1` | معرّف الجهاز ← المركبة المرتبطة به (يتضمن VIN) |
| `live_favorites_v1` | مفاتيح القراءات المفضلة |
| `live_recordings_v1.<vehicleId>` | آخر 20 تسجيلاً حياً |

لا يستدعي أي ملف من ملفات الخدمات في هذا النطاق الخادم مباشرة. المتحكم وصندوق الإرسال يتوليان ذلك.

<a id="s13"></a>

## 13. تحليل الفيرموير

### مصادر الفيرموير واختصارات المسارات

اختصارات المسارات المستخدمة في المراجع:

| الاختصار | المسار الكامل |
|---|---|
| `telelogger.ino`، `config.h`، `teleclient.cpp/.h`، `telestore.cpp/.h`، `dataserver.cpp` | `Freematics-master/firmware_v5/telelogger/` |
| `FreematicsPlus.cpp/.h`، `FreematicsOBD.cpp/.h`، `FreematicsBase.h`، `FreematicsNetwork.cpp/.h`، `FreematicsMEMS.cpp/.h`، `FreematicsGPS.cpp/.h` | `Freematics-master/libraries/FreematicsPlus/` |
| `OBD.h`، `obd_detect.h`، `ble_spp_server.c/.h` | `Freematics-master/libraries/FreematicsPlus/utility/` |

الإصدار في الشيفرة: `FIRMWARE_NAME "telelogger"`، `FIRMWARE_VERSION "5.3.0"`، `BLE_PROTOCOL_VERSION 2` (`telelogger.ino:51-53`).

### الفصل بين المنفَّذ والمدعوم عتادياً وما يحتاج عملاً

| المستوى | المحتوى |
|---|---|
| **منفّذ في الفيرموير** | خادم BLE وبروتوكول v2، محرك كشف البروتوكول، تمرير OBD للقراءة فقط (01/02/03/05/06/07/09/0A)، ‏UDS محدود (19 01، 19 02، 22) على CAN 11-bit، قراءة VIN وDTC ومسحها، GNSS، ‏MEMS، تسجيل SD، رفع القياسات عبر Wi-Fi أو الشبكة الخلوية، وضع السكون والإيقاظ بالحركة |
| **مدعوم عتادياً أو في المكتبة وغير مستخدم في telelogger** | J1939 (`PROTO_J1939`)، ‏CAN خام ISO 11898 ‏(`0xC`–`0xF`)، التنصت على CAN ‏(`COBD::sniff`)، دمج الاتجاه 9-DoF ‏(`CQuaterion`، لا يُفعَّل لأن `begin()` تُستدعى دون `fusion`)، ‏PSRAM (معطّل في `platformio.ini:13`)، خادم HTTP المحلي (`ENABLE_HTTPD 0`)، مدخلا الحساسات الخارجية (`LOG_EXT_SENSORS` غير معرّف)، شاشة OLED (`ENABLE_OLED` غير معرّف) |
| **يحتاج تعديل فيرموير** | توثيق اتصال BLE وتشفيره، منع السكون أثناء جلسة تطبيق نشطة، تنزيل ملفات SD عبر BLE، تحديث لاسلكي (لا يوجد كود OTA، وجدول الأقسام فيه `app0` واحد فقط)، فك DTC وVIN لصيغة K-Line داخل المكتبة |
| **يحتاج معالجاً مساعداً مختلفاً أو عتاداً إضافياً** | VAG KW1281 وVW KWP2000 على العنوان 0x01، ‏J1850 PWM/VPW (لا يوجد ضمن `OBD_PROTOCOLS`، ويعلنه الفيرموير `NOTSUP`) |
| **يحتاج اختباراً فعلياً** | كل البروتوكولات على مركبات حقيقية، `ATH1` وتعدد PID وUDS عبر المعالج المساعد، استقبال GNSS، السكون والإيقاظ، الرفع الشبكي |

الاختبار العتادي الوحيد الموثق في المشروع (`TEST_REPORT.md:274-303`، لم يُتحقق منه هنا): وميض 5.2.0 ثم 5.2.1 على وحدة المالك، وتجربة على مركبة K-Line واحدة (Golf Mk4) انتهت **بعدم الاتصال**. رفض المعالج المساعد الأوامر `ATKW0` و`ATST FF` و`ATSP 10`، وقبل `ATSP 0`. ولا يوجد سجل اتصال ناجح بأي مركبة.

### المخطط المعماري للفيرموير

```mermaid
flowchart TB
  APP["تطبيق DriveScope"] <-->|"BLE: FFE1 كتابة / FFE2 إشعار"| BLE["ble_spp_server.c<br/>خدمة ABF0، طابور 4 أوامر"]
  subgraph ESP["ESP32 - telelogger 5.2.1"]
    BLE --> PB["processBLE / bleHandleCommand"]
    PB --> DET["محرك الكشف detRun / detDue"]
    PB --> PASS["تمرير OBD / OBDH / UDS"]
    LOOP["loop إلى process<br/>كل 1 إلى 5 ثوانٍ"] --> PB
    LOOP --> DET
    LOOP --> POLL["processOBD: ثمانية PID"]
    LOOP --> GPS["processGPS"]
    LOOP --> MEMS["processMEMS"]
    LOOP --> BUF["CBufferManager<br/>32 خانة × 256 بايت"]
    LOOP --> SD["SDLogger: ملف CSV"]
    BUF --> TEL["مهمة telemetry"]
    LOOP --> SB["standby"]
    SB -->|"حركة 0.4g أو أمر ON"| RST["ESP.restart"]
    NVS[("NVS: storage")] --- PB
    NVS --- DET
  end
  DET --> COBD["COBD + CLink_UART"]
  PASS --> COBD
  POLL --> COBD
  COBD <-->|"UART 115200، أوامر AT"| COP["المعالج المساعد<br/>فيرموير مغلق"]
  COP <-->|"CAN 6/14 أو K-Line 7"| ECU["وحدة التحكم ECU"]
  GPS <--> GNSS["مستقبل GNSS"]
  MEMS <-->|"I2C 21/22"| IMU["ICM-42627 أو ICM-20948"]
  TEL -->|"UDP 8081 غير مشفّر"| HUB["خادم Freematics Hub"]
```

### العتاد الذي يقوده الفيرموير

التعريفات في `FreematicsPlus.h:25-73` و`config.h`.

| الكتلة | الواجهة | التفاصيل | الملف |
|---|---|---|---|
| المعالج المساعد OBD | ‏UART2، ‏RX=13، ‏TX=14، سرعة 115200، إعادة الضبط GPIO15 | يُعرَّف بأمر `ATI`، ومنه `devType`. كل ما يخص CAN وK-Line داخله، وفيرمويره غير موجود في المستودع. مسار SPI ‏(`CLink_SPI`) موجود لكنه معطّل بـ `#if 0` | `FreematicsPlus.cpp:915-998` |
| BLE | راديو ESP32 | خادم GATT فقط، ولا يوجد Bluetooth Classic | `ble_spp_server.c` |
| GNSS | استقبال تسلسلي برمجي على GPIO34/26 بسرعة 38400 عند وجود المعالج المساعد، أو عبر المعالج نفسه | `gpsBeginExt()` أولاً ثم `gpsBegin()` بأوامر `ATGPSON` و`ATGPS`. إعدادات u-blox M10 ‏(GGA بمعدل 5Hz، و`NAV_PVT` معطّل) | `FreematicsPlus.cpp:509-740` |
| MEMS | ‏I2C ‏SDA=21، ‏SCL=22، ‏100kHz | يُجرَّب ICM-42627 ثم ICM-20948. دعم MPU-9250 معلّق | `telelogger.ino:2444-2475` |
| microSD | ‏SPI، ‏CS=5، ‏1MHz | سجل CSV في `/DATA` | `telestore.cpp:154-202` |
| مودم خلوي | ‏UART1، ‏RX=35، ‏TX=2 (أو 32/33 عندما `devType==13`)، الطاقة GPIO27 | ‏SIM7600/7670/7070/5360 | `FreematicsNetwork.cpp:210-378` |
| قياس الجهد | ‏`A0` إن كان `devType > 12`، وإلا الأمر `ATRV` | المعامل 45/4095 | `telelogger.ino:297-301`، `:1126-1131` |
| مؤشر LED وطنّان | GPIO4 وGPIO25 | نغمة 50ms عند نجاح الاتصال بالخادم | `telelogger.ino:588-595`، `:1377`، `:1403` |

ملاحظة: تصف `DEVICE_CAPABILITIES.md` الوحدة بأنها غير متوقعة الاحتواء على مودم. لكن سجل الإقلاع الموثق على وحدة المالك (`TEST_REPORT.md:281`) يحوي `NO SIM CARD`، وهذا النص لا يُطبع إلا بعد نجاح `teleClient.cell.begin()` ‏(`telelogger.ino:1225-1242`). الأرجح إذن أن المودم موجود في تلك الوحدة.

### الإقلاع والحلقة الرئيسية والمهام

**الإقلاع `setup()` ‏(`telelogger.ino:2373`) بالترتيب:**

1. تهيئة NVS وفتح الحيّز `storage` وقراءة إعدادات الشبكة (`loadConfig`).
2. المنفذ التسلسلي 115200، ثم اشتقاق `devid` من ثمانية رموز مأخوذة من عنوان MAC ‏(`genDeviceID`).
3. حجز المخازن: 32 خانة × 256 بايت دون PSRAM ‏(`config.h:42-50`).
4. `sys.begin()` للربط بالمعالج المساعد، ثم تثبيت `detLinkIdle` كدالة انتظار، ثم `detLoadConfig()`.
5. كشف MEMS، ثم ضبط `STATE_WORKING`، ثم `ble_init("FreematicsPlus")`.
6. `initialize()`: معايرة MEMS (ثانية واحدة)، ‏GNSS، جولة الكشف `BOOT`، ‏SD، ثم قراءة VIN وDTC إن اتصلت ECU ‏(`telelogger.ino:907-996`).
7. إنشاء مهمة `telemetry` بأولوية 2 ومكدّس 8192 (`:2501`).

يبدأ الإعلان عبر BLE قبل جولة الكشف الأولى، لذلك يجيب الجهاز أثناءها عبر `detLinkIdle()`.

**الحلقة `loop()` ‏(`:2508`):** إن غابت `STATE_WORKING` استُدعي `standby()` ثم `initialize()`، وإلا `process()`. كل دورة من `process()` ‏(`:1071-1219`) تنفّذ بالترتيب: طلبات DTC المؤجلة، طلب إعادة ضبط الجلسة، قراءة PID أو جولة كشف مستحقة، الجهد، MEMS، ‏GNSS، الكتابة على SD، ثم خدمة BLE حتى نهاية الفاصل الزمني.

**قراءة PID الذاتية `processOBD()` ‏(`:652`):**

| الطبقة | المعرّفات | المعدل |
|---|---|---|
| 1 | السرعة، RPM، الخانق، حمل المحرك | كل دورة |
| 2 | ضغط الوقود، تقديم الشرارة | واحد في الدورة بالتناوب |
| 3 | حرارة المبرّد، حرارة الهواء | واحد في الدورة بالتناوب بعد الطبقة 2 |

تتوقف الدورة عند أول قراءة فاشلة. وبعد 3 أخطاء متتالية (`MAX_OBD_ERRORS`) تبدأ استعادة الجلسة.

**الفاصل الزمني حسب السكون** (`config.h:129-130`): أقل من 10s دون حركة ← 1000ms، أقل من 60s ← 2000ms، أقل من 180s ← 5000ms، ثم السكون.

**المهام المتزامنة:** مهمة Arduino الرئيسية، ومهمة `telemetry`، ومهمة فك GNSS ‏(`taskGPS`، أولوية 1)، ومهام مكدّس Bluedroid.

**المراقبة الزمنية:** `esp_task_wdt_init(600, 0)` ‏(`FreematicsPlus.cpp:921`)، أي مهلة 600s دون إعادة تشغيل عند انتهائها. لا تُسجَّل الحلقة الرئيسية في المراقب، فلا يوجد تعافٍ تلقائي من التجمّد.

### علامات الحالة

المعرّفة في `telelogger.ino:56-65`، وتُدار بالصنف `State` (قراءة ثم كتابة غير ذرّية من مهمتين).

| العلامة | القيمة | تُضبط عند | تُمسح عند |
|---|---|---|---|
| `STATE_STORAGE_READY` | 0x1 | نجاح `logger.init()` | السكون |
| `STATE_OBD_READY` | 0x2 | نجاح جولة كشف | فقد ECU، `OBDRESET`، السكون |
| `STATE_GPS_READY` | 0x4 | نجاح `initGPS()` | السكون، إعادة ضبط GNSS |
| `STATE_MEMS_READY` | 0x8 | نجاح كشف الحساس | لا تُمسح |
| `STATE_NET_READY` | 0x10 | نجاح الاتصال بالخادم | انقطاع الشبكة |
| `STATE_GPS_ONLINE` | 0x20 | نقطة GNSS صالحة | السكون، إعادة ضبط GNSS |
| `STATE_CELL_CONNECTED` | 0x40 | نجاح تسجيل المودم | انقطاعه |
| `STATE_WIFI_CONNECTED` | 0x80 | اتصال Wi-Fi مع الخادم | انقطاعه |
| `STATE_WORKING` | 0x100 | الإقلاع و`initialize()` | السكون، `OFF`، ‏"ECU OFF" |
| `STATE_STANDBY` | 0x200 | `standby()` أو `OFF` | `ON` أو الإيقاظ |

### السكون والإيقاظ وأثرهما على BLE

**ما يُدخل الجهاز في السكون:**

1. **مؤقت الوقوف:** 180s دون سرعة ≥ 2 km/h من PID 010D أو من GNSS ‏(`telelogger.ino:685-686`، `:755-756`، `:1194-1211`). لا يحدّث المؤقتَ أي شيء آخر: لا اتصال BLE، ولا أوامر التطبيق، ولا RPM.
2. فقد ECU: ثلاثة أخطاء ثم فشل الاستعادة ("ECU OFF"، ‏`:1103-1109`).
3. الأمر `OFF`.

**ما يحدث في `standby()` ‏(`:1515-1561`):** إغلاق ملف SD، إطفاء GNSS ‏(`GNSS_ALWAYS_ON 0`)، مسح `OBD_READY`، ثم `ATR` و`ATLP` للمعالج المساعد، ثم معايرة MEMS وانتظار الحركة. يبقى BLE متصلاً وتُعالج الأوامر أثناء الانتظار، لكن أوامر المركبة ترد `ERR:NO_OBD`.

**الإيقاظ:** حركة ≥ 0.4g ‏(`MOTION_THRESHOLD`) أو الأمر `ON`. في الحالتين يُستدعى `sys.resetLink()` ثم `ESP.restart()` لأن `RESET_AFTER_WAKEUP 1` ‏(`config.h:169`، `telelogger.ino:1553-1559`).

**الأثر على التطبيق:**

- كل إيقاظ يقطع BLE ويعيد الإقلاع، فيُفقد سجل الكشف والتلميح `PHINT` وقيم DTC وVIN المخزنة في الذاكرة.
- يرسل التطبيق `ON` في كل مصافحة (`lib/ble_obd_service.dart:932`). إن كان الجهاز ساكناً فهذا الأمر يعيد تشغيله بعد الرد `OK`. يتحسّب التطبيق لذلك بتكرار `VER?`.
- الفحص الشامل والمحرك يعمل والمركبة واقفة ينقطع بعد ثلاث دقائق من آخر حركة.
- جولات الكشف المتباعدة (120 ثم 240 ثم 300s) لا تُبلغ عملياً في مركبة واقفة، لأن السكون يسبقها.

أثناء السكون توقظ مهمة `telemetry` الشبكة كل 900s ‏(`PING_BACK_INTERVAL`) لإرسال إشارة حياة (`telelogger.ino:1315-1354`).

### خادم BLE

| البند | القيمة | المرجع |
|---|---|---|
| الاسم المعلَن | `FreematicsPlus` (ثابت لكل الأجهزة) | `ble_spp_server.c:46-53`، `telelogger.ino:2494` |
| الخدمة | `0xABF0` | `ble_spp_server.c:35` |
| الأوامر | `0xFFE1`، خاصيتا Write وWrite Without Response، الحد 20 بايت | `ble_spp_server.c:37`، `:111`، `ble_spp_server.h:19` |
| الردود | `0xFFE2`، خاصيتا Read وNotify مع CCCD | `ble_spp_server.c:38`، `:110` |
| `0xFFE3` و`0xFFE4` | معرّفان وغير منشأين (`#if 0`) | `ble_spp_server.c:139-164` |
| فاصل الإعلان | 20–40ms، قابل للاتصال، كل القنوات | `ble_spp_server.c:66-73` |
| MTU | 23 افتراضياً، تُحفظ القيمة المتفاوض عليها وتعود إلى 23 عند الانقطاع | `ble_spp_server.c:341-343`، `:364` |
| تقسيم الرد | أجزاء بطول `MTU−3` (لا تقل عن 20) بفاصل 10ms | `ble_spp_server.c:230-253` |
| الطابور | 4 أوامر، ويُسقط الأقدم عند الامتلاء | `ble_spp_server.c:311-315`، `:475` |
| الاتصالات | معرّف اتصال واحد محفوظ، ويُستأنف الإعلان عند الانقطاع | `ble_spp_server.c:354-373` |
| **الأمان** | **لا اقتران ولا تشفير ولا مصادقة**: الأذونات `ESP_GATT_PERM_WRITE` و`READ` العادية، ولا يوجد أي إعداد SMP | `ble_spp_server.c:166-189` |

**تأطير الرد:** نص ASCII ينتهي بـ `\r` واحدة، والأسطر الداخلية `\n`. حجم الرد الأقصى 400 بايت (`BLE_RESP_MAX`). الوسم الاختياري `#tag:` من 1–6 أحرف وأرقام يُعاد في بداية الرد (`telelogger.ino:2079-2092`).

### السياق الآمن وغير الآمن وتأجيل الأوامر

`processBLE(timeout, obdSafe)` ‏(`telelogger.ino:2357`) تُستدعى من سياقين:

| السياق | من أين | السلوك |
|---|---|---|
| آمن | نهاية `process()` ‏(`:1217`) وانتظار السكون (`:1053`) | ينفّذ الأمر المؤجل أولاً، ثم أمراً من الطابور |
| غير آمن | `OBD::idleTasks()` ‏(`:171`) و`detLinkIdle()` ‏(`:573`) أثناء معاملة UART جارية | يجيب فوراً عما لا يحتاج رابط OBD، ويؤجل الباقي |

الأوامر المؤجلة (`bleNeedsObdLink`، ‏`:1719-1729`): `OBD` و`OBDH` و`UDS` و`PROTO?`، و`01xx` عندما لا توجد قيمة أحدث من 15s. خانة التأجيل واحدة، والأمر الثاني يُرد عليه `ERR:BUSY`. زمن الانتظار دورة واحدة: نحو 1s أثناء السير، وحتى 5s عند الوقوف، أو حتى نهاية جولة الكشف.

طلبات DTC ومسحها وإعادة ضبط الجلسة لا تُؤجَّل بهذه الخانة، بل بعلامات تنفذها `process()` ‏(`:1079-1099`).

### أوامر BLE كاملة

المعالج `bleHandleCommand()` ‏(`telelogger.ino:2070-2354`). العمود "ECU" يعني حاجة الأمر إلى جلسة مركبة قائمة (`STATE_OBD_READY`) لإعطاء نتيجة مفيدة. الأمر غير المعروف يُرد عليه `ERROR`.

**أوامر الإصدار الأول (v1)**

| الأمر | الرد | ECU | ملاحظات |
|---|---|---|---|
| `UPTIME`، `TICK` | ميلي ثانية منذ الإقلاع | لا | |
| `BATT` | `%.2f` فولت | لا | من `A0` بمعامل 42، بخلاف بقية الكود (45) |
| `RESET` | لا رد | لا | يغلق ملف SD ويعيد التشغيل |
| `OFF` | `OK` | لا | يدخل السكون بعد نهاية الدورة |
| `ON` | `OK` | لا | إن كان ساكناً: إعادة تشغيل |
| `ON?` | `0` أو `1` | لا | |
| `APN?`، `APN=` | القيمة أو `DEFAULT`، ثم `OK` أو `ERR` | لا | NVS |
| `SSID?`، `SSID=` | القيمة أو `-`، ثم `OK` أو `ERR` | لا | NVS، و`-` تعني المسح |
| `WPWD?`، `WPWD=` | **كلمة مرور Wi-Fi نصاً صريحاً** أو `-` | لا | NVS |
| `NET_OP`، `NET_IP`، `NET_PACKET`، `NET_DATA`، `NET_RATE`، `RSSI` | قيمة أو `-` | لا | حالة الرفع الشبكي |
| `TEMP`، `ACC`، `GYRO`، `GF` | عدد، أو `x/y/z` | لا | قيم MEMS |
| `ATE0`، `ATE1` | `OK` | لا | الصدى |
| `FS` | حجم ملف السجل بالبايت | لا | |
| `01xx` | قيمة عشرية مطبّعة أو `N/A` | نعم | من الذاكرة إن كانت أحدث من 15s |
| `VIN` | 17 رمزاً أو `N/A` | لا (مخزّن) | يُقرأ في `initialize()` فقط |
| `LAT`، `LNG`، `ALT`، `SAT`، `SPD`، `CRS` | قيمة، أو `ERROR` إن لم يعمل المستقبل | لا | ترجع `0.000000` قبل أول تثبيت، وآخر موقع بلا عمر بعد فقده |
| `03` | `43 <عدد> <أزواج>` | لا يُفحص | من الذاكرة، ويطلب قراءة حية لاحقة |
| `DTCS?` | كالسابق | لا يُفحص | دون طلب قراءة |
| `02` | `42 <عدد> <أزواج>` | لا يُفحص | نسخة من أكواد 03، **وليست Freeze Frame** |
| `DTC?` | `DTC=<n>` | لا يُفحص | |
| `DTCS>` | `REQ` | لاحقاً | طلب قراءة حية |
| `DTCCLR` | `OK` أو `ERR:MOVING` | لاحقاً | `OK` تعني "سُجّل الطلب" لا "تم المسح" |

**أوامر الإصدار الثاني (v2)**

| الأمر | الرد | ECU | ملاحظات |
|---|---|---|---|
| `VER?` | `FW=telelogger 5.3.0;BLEP=2;BUILD=<تاريخ>` | لا | |
| `CAP?` | `BLEP;OBD;GNSS;MEMS;STORAGE;WIFI;DEV;MTU;TAGS;CMDS;OBDMODES;UDS;MAXRESP` | لا | قدرات وقت البناء لا حالة العتاد |
| `STAT?` | `OBD;STBY;WORK;GPS;MEMS;STOR;V;UP;OBDERR;OBDTO;VIN;DET;PROTO` | لا | `PROTO=FF` يعني لا جلسة. ‏`V` لا تُحدَّث أثناء السكون |
| `PROTO?` | `DPN;DP;SEL;CACHED;BUS;BITS` | نعم | `ATDPN` ثم `ATDP`، أو `ERR:NO_OBD` و`ERR:TIMEOUT` |
| `OBD <hex>` | رد ELM منقّى | نعم | 2–12 خانة زوجية، للأوضاع المسموحة فقط |
| `OBDH <hex>` | كالسابق مع عناوين ECU | نعم | `ATH1` ثم `ATH0` |
| `UDS <7E0-7E7> <6 hex>` | رد خام | نعم | CAN 11-bit فقط، وإلا `ERR:PROTOCOL` |

**أوامر الكشف (5.2.0 فأحدث، لا تمس رابط OBD)**

| الأمر | الرد | الأثر |
|---|---|---|
| `DET?` | `DET;MODE;ROUND;STEP;STEPS;TRY;PASS;T;ARES;ECU;ACTIVE;AUTO;BITS;SEL;CACHED;HINT;LAST;LASTMS;FAILS;NEXT;PID00;V;DESC` | قراءة |
| `PROTOS?` | `PROTOS=<id:code:bus:baud:init:flags>,…;NOTSUP=J1850_PWM,J1850_VPW` | قراءة |
| `DETLOG? [n]` | ترويسة `DETLOG=<أول>-<نهاية>;NEXT=<n>;NOW=<ms>` ثم المدخلات | قراءة مقسّمة، 24 مدخلاً |
| `DETECT` | `OK`، `OK:CONNECTED`، `OK:RUNNING`، `ERR:STANDBY` | جولة `USER` |
| `DETECT FULL` | كالسابق | جولة كاملة، وتغلق الجلسة القائمة |
| `OBDRESET` | `OK`، `ERR:STANDBY` | `ATPC` ثم جولة جديدة |
| `PROTO=<id>` أو `PROTO=AUTO` | `OK`، `OK:VOLATILE`، `ERR:FORMAT`، `ERR:UNSUPPORTED` | يُحفظ في NVS |
| `PROTOCLR` | `OK`، `ERR:NVS` | يمحو الاختيار والذاكرة والتلميح |
| `PHINT=<id>` أو `PHINT=AUTO` | `OK`، `ERR:FORMAT`، `ERR:UNSUPPORTED` | في RAM فقط |
| `MON?`، `MON+<id>`، `MON=0`، `MONV?`، `MONSCAN=<ms>`، `MONP=<n>`، `MONRAW?` | `BLUETOOTH_PROTOCOL_SPECIFICATION.md` §8.8 | 5.3.0: استقبال الأبواب والأضواء فقط، لا إرسال إلى السيارة |

مع اختيار يدوي محفوظ، لا يجرّب `DETECT FULL` إلا البروتوكول المختار (`obd_detect.h:373-381`).

### قيود التمرير

| القيد | القيمة | المرجع |
|---|---|---|
| الأوضاع المسموحة | 01، 02، 03، 05، 06، 07، 09، 0A | `telelogger.ino:1737` |
| المرفوضة | 04 (مسح) و08 (تحكم) وغيرها ← `ERR:DENIED` | `:1750` |
| خدمات UDS | `19 01`، `19 02`، `22 xx xx` | `:1823` |
| عناوين UDS | `7E0` إلى `7E7`، ثم يُستعاد `ATSH 7DF` | `:1816`، `:1863` |
| غير متاح | جلسات موسعة، وصول أمني، كتابة، مسح عناوين، وحدات خارج `7E0`–`7E7` مثل ABS وSRS ذات العناوين الخاصة بالصانع | `:1807-1811` |
| المهلة | 3000ms، أو 5000ms لأوضاع DTC، وتمتد 30s كلما ظهر `...` | `:1654-1655`، `FreematicsPlus.cpp:301-311` |
| حجم رد UART | 255 حرفاً (`rx[256]`)، أي أقل من حد BLE ‏(400) | `telelogger.ino:1756`، `:1827` |

المسار الوحيد الذي يغيّر شيئاً في ECU هو `DTCCLR` ‏(الوضع 04). الحارس: يُرفض إن كانت آخر سرعة أحدث من 15s وأكبر من صفر.

### محرك كشف البروتوكول

الملفات: `obd_detect.h` (جدول ودوال بحتة)، `FreematicsOBD.cpp` ‏(`init`، ‏`probePID`، ‏`detectProtocol`، ‏`getProtocol`)، و`telelogger.ino:217-577` (الجدولة والحفظ والسجل).

**البروتوكولات** (`obd_detect.h:76-87`). الأرقام من ترقيم Freematics، وفيه 8 و9 معكوسان عن ELM327.

| المعرّف | الرمز | الناقل | مهلة المحاولة | الإعادة / الاستراحة | تلقائي | يدوي |
|---|---|---|---|---|---|---|
| 0 | `AUTO` (بحث المعالج المساعد) | — | 12000ms | محاولة واحدة / 1500ms | نعم | نعم |
| 6 | `CAN11_500` | CAN | 1500ms | 200 / 300ms | نعم | نعم |
| 7 | `CAN29_500` | CAN | 1500ms | 200 / 300ms | نعم | نعم |
| 9 | `CAN11_250` | CAN | 1500ms | 200 / 300ms | نعم | نعم |
| 8 | `CAN29_250` | CAN | 1500ms | 200 / 300ms | نعم | نعم |
| 5 | `KWP_FAST` | K-Line | 3000ms | 1000 / 1500ms | نعم | نعم |
| 4 | `KWP_5BAUD` | K-Line | 6000ms | 2500 / 2500ms | نعم | نعم |
| 3 | `ISO9141` | K-Line | 6000ms | 2500 / 2500ms | نعم | نعم |
| 10 (hex) | `KW1281` تجريبي | K-Line | 8000ms | 3000 / 3000ms | لا | نعم، وقد رفضه المعالج المساعد على وحدة المالك |

**خطوات المحاولة الواحدة (`COBD::init` مع خيارات):** تفريغ UART ← `ATZ` (حتى 3 مرات) ← `ATE0` و`ATH0` ← `ATSP n` ← أوامر إضافية للمحوّل ← إرسال `0100` (أو `010D` لـ KW1281) ← قبول النجاح فقط عند سطر سداسي صحيح `41 00` يتبعه 4 بايتات على الأقل ← تحميل خريطة PID.

**الجولات:**

| الجولة | متى | المحتوى |
|---|---|---|
| `BOOT` | الإقلاع | التلميح أو آخر بروتوكول ناجح، وإلا `AUTO` |
| `FULL` | أول إعادة بعد 5s، ثم بعد 60 و120 و240 ثم كل 300s | المحفوظ ← `AUTO` ← 6، 7، 9، 8، 5، 4، 3 ← ممر توافق K-Line |
| `SHORT` | كل 5s بين الجولات الكاملة | محاولة واحدة |
| `MANUAL` | كل 5s مع اختيار يدوي | البروتوكول المختار فقط |
| `IGNITION` | ارتفاع الجهد ≥ 0.8V إلى ≥ 13.2V | المحفوظ، أو جولة كاملة إن لم يوجد |
| `RECOVER` | 3 أخطاء قراءة متتالية | البروتوكول نفسه ← `AUTO` |
| `USER`، `USER_FULL` | من التطبيق | قصيرة أو كاملة، مع ممر التوافق |

ممر التوافق يعيد البروتوكولين 4 و3 مع `ATKW0` و`ATST FF` إذا ظهر دليل على وجود K-Line ‏(`BUS_INIT` أو `DATA_ERROR` أو `INVALID`).

**أسباب الفشل (`OBD_INIT_RESULT`):** ‏`NO_LINK`، ‏`NO_ADAPTER`، ‏`PROTO_REJECTED`، ‏`TIMEOUT`، ‏`NO_DATA`، ‏`UNABLE`، ‏`BUS_INIT`، ‏`BUS_ERROR`، ‏`DATA_ERROR`، ‏`INVALID`، ‏`STOPPED`، ‏`REJECTED_CMD`. تُعرض للجولة السببَ الأعلى وزناً (`obdResultWeight`).

```mermaid
flowchart TB
  START["إقلاع أو إيقاظ"] --> LOAD["detLoadConfig: OBD_PSEL و OBD_PLAST"]
  LOAD --> BOOT["جولة BOOT"]
  BOOT --> OK{"رد 41 00 صالح؟"}
  OK -->|"نعم"| CONN["detConnected: قراءة ATDPN و ATDP<br/>حفظ OBD_PLAST<br/>OBD_READY"]
  OK -->|"لا"| DUE{"detDue كل دورة"}
  DUE -->|"طلب من التطبيق"| USER["USER أو USER_FULL"]
  DUE -->|"ارتفاع الجهد إلى 13.2V"| IGN["IGNITION"]
  DUE -->|"اختيار يدوي، كل 5s"| MAN["MANUAL"]
  DUE -->|"حان موعد الجولة الكاملة"| FULL["FULL: AUTO ثم CAN ثم K-Line"]
  DUE -->|"غير ذلك، كل 5s"| SHORT["SHORT"]
  FULL --> EV{"دليل K-Line؟"}
  EV -->|"نعم"| COMPAT["KCOMPAT: ATKW0 و ATST FF"]
  EV -->|"لا"| OK
  COMPAT --> OK
  USER --> OK
  IGN --> OK
  MAN --> OK
  SHORT --> OK
  CONN -->|"3 أخطاء قراءة"| REC["RECOVER: نفس البروتوكول ثم AUTO"]
  REC -->|"نجاح"| CONN
  REC -->|"فشل"| STBY["ECU OFF ثم السكون"]
  DUE -->|"180s دون حركة"| STBY
  STBY -->|"حركة أو ON"| START
```

### أكواد الأعطال وVIN

**القراءة `COBD::readDTC()` ‏(`FreematicsOBD.cpp:123`):** ترسل `03`، وعند `NO DATA` تجرّب حتى خمس صيغ أخرى (`0301`–`0305`)، بمهلة 30s لكل محاولة. تُفسّر صيغة CAN فقط (`43 <عدد> <أزواج>`). تحفظ 6 أكواد كحد أقصى من أول `43` في الرد، دون نسبة إلى ECU.
- **المسار الكامل للتطبيق v2** هو `OBDH 03` و`07` و`0A`، ويفك التطبيق الإطارات بنفسه.
- **المسح `COBD::clearDTC()` ‏(`:160`):** يرسل `04` ويتجاهل الرد.
- **VIN ‏(`COBD::getVIN`، ‏`:320`):** يرسل `0902` مرتين كحد أقصى، ويقبل صيغة ISO-TP فقط (`0: 49 02 01`). يُستدعى من `initialize()` وحدها.
- **قيم PID المطبّعة (`normalizeData`)** أعداد صحيحة، فتفقد الكسور (مثلاً جهد وحدة التحكم يُقرَّب إلى فولت كامل). التمرير `OBD` يعيد البايتات الخام.

### GNSS وMEMS

`processGPS()` ‏(`telelogger.ino:704`) تتجاهل القفزات الأكبر من 0.001 درجة بين نقطتين متتاليتين، وتكتب الوقت والموقع والارتفاع والسرعة والاتجاه وعدد الأقمار وHDOP.
- بعد 300s دون نقطة جديدة يُعاد تشغيل المستقبل (`GNSS_RESET_TIMEOUT`).
- يطبع الفيرموير الإحداثيات على المنفذ التسلسلي (`:769-781`).
- `processMEMS()` ‏(`:800`) تحسب متوسط التسارع بعد طرح الانحراف. لا تُستخدم الحركة لتمديد العمل (الكود معطّل بـ `#if 0` عند `:840`)، بل للإيقاظ فقط.

### التخزين على SD

`SDLogger` يكتب ملفاً جديداً في كل إقلاع: `/DATA/<n>.CSV`، سطر لكل قيمة بصيغة `<PID hex>,<قيمة>`. يُفرَّغ الملف عند كل كيلوبايت. الملف نصي وغير مشفّر ويحوي الموقع، ولا يُحذف القديم منه تلقائياً. لا يوجد أمر BLE لتنزيله، وخادم HTTP الذي يعرضه معطّل.

### رفع القياسات إلى الشبكة والخصوصية

**هل هو مفعّل افتراضياً؟** نعم في البناء: مهمة `telemetry` تعمل دائماً، والوجهة الافتراضية هي خادم Freematics Hub التابع للشركة المصنّعة (العنوان في `config.h:91`)، عبر UDP منفذ 8081. لا علاقة له بخادم DriveScope.

**متى يحدث الرفع فعلاً؟** عند توفر أحد المسارين:

- Wi-Fi: فقط إذا حُفظ SSID (القيمة الافتراضية فارغة، `config.h:83`).
- خلوي: يحاول الفيرموير تشغيل المودم **دائماً** عند غياب Wi-Fi ‏(`telelogger.ino:1391-1405`)، دون أي إعداد من المستخدم. وجود شريحة بيانات صالحة يكفي لبدء الرفع.

**ما الذي يُرسل؟**

| الحدث | المحتوى | المرجع |
|---|---|---|
| دخول، إعادة اتصال، خروج، إشارة حياة | `devid`، زمن التشغيل، قوة الإشارة، **VIN** | `teleclient.cpp:228-247` |
| حزمة بيانات كل دورة | `devid`، قيم PID، جهد البطارية، التسارع، حرارة الجهاز، **الإحداثيات والسرعة والاتجاه** | `telelogger.ino:1432-1452` |

لا تُرسل أكواد DTC. بروتوكول UDP **غير مشفّر** وفيه مجموع تحقق بسيط فقط. الردود الواردة تُستخدم لضبط الساعة ورقم التغذية، ولا يُنفَّذ أي أمر وارد (`teleclient.cpp:461-500`).

**لا يعرض التطبيق ولا الفيرموير مفتاحاً لإيقاف الرفع.** الإيقاف يتطلب إزالة الشريحة ومسح SSID، أو بناء فيرموير معدّل.

**بدائل النقل:** ‏`PROTOCOL_HTTPS_POST` و`PROTOCOL_HTTPS_GET` غير مستخدمين. مسار Wi-Fi فيهما يستخدم `WiFiClient` دون TLS ‏(`FreematicsNetwork.h:98`)، ومسار GET لا يُترجم (انظر المشاكل).

**سلوك الإخفاق:** 5 أخطاء إرسال تعيد تشغيل الوصلة، وفشل المودم يوقف المحاولة 3 دقائق. عند امتلاء المخزن تُحذف أقدم خانة. عند حرارة جهاز ≥ 75 درجة تُفرَّغ المخازن دون إرسال ما فيها.

**خادم HTTP المحلي** (`dataserver.cpp`): نقاط `api/live` و`api/info` و`api/list` و`api/data` و`api/log` و`api/delete`، دون مصادقة، وبنقطة اتصال لها اسم وكلمة مرور افتراضيان ثابتان في `config.h:117-118` (من شيفرة المصنّع). كله **معطّل** في البناء الحالي.

### مفاتيح NVS

الحيّز `storage`، غير مشفّر.

| المفتاح | النوع | المحتوى | يُكتب من |
|---|---|---|---|
| `CELL_APN` | نص | APN | `APN=` |
| `WIFI_SSID` | نص | اسم الشبكة | `SSID=` |
| `WIFI_PWD` | نص | كلمة مرور الشبكة (نص صريح) | `WPWD=` |
| `OBD_PSEL` | u8 | الاختيار اليدوي | `PROTO=` |
| `OBD_PLAST` | u8 | آخر بروتوكول ناجح | `detConnected()` |

النسخة الاحتياطية الكاملة من الفلاش تحتوي هذه القيم، فيجب التعامل معها كملف حساس.

### ملخص المهل

| العملية | المهلة |
|---|---|
| قراءة PID واحدة | 1000ms |
| `readDTC`، `clearDTC`، `getVIN`، خريطة PID | 30000ms لكل طلب |
| أوامر AT في التمرير | 1000ms |
| انتظار Wi-Fi | 5s |
| تسجيل المودم | 30s |
| رد خادم UDP | 5s خلوي، 100ms ‏Wi-Fi، ثلاث محاولات |
| مزامنة الخادم | 120s |
| فحص قوة الإشارة | 10s |

### مكتبة FreematicsPlus

| الصنف أو الملف | الدور |
|---|---|
| `FreematicsESP32` | تهيئة اللوحة، الربط، GNSS، المودم، الطنّان، إعادة ضبط المعالج المساعد |
| `CLink`، `CLink_UART`، `CLink_SPI` | نقل الأوامر إلى المعالج المساعد. أضيف `flushInput` و`setIdleCallback` و`progressSeen` في 5.2.0 |
| `COBD` | أوامر AT وقراءة PID وDTC وVIN وكشف البروتوكول |
| `obd_detect.h`، `OBD.h` | جدول البروتوكولات، تصنيف الردود، تعريفات PID وأنواع الكشف |
| `TinyGPS` ‏(`FreematicsGPS`) | تحليل NMEA ‏(RMC وGGA) |
| `MEMS_I2C`، `ICM_42627`، `ICM_20948_I2C`، `MPU9250`، `CQuaterion` | تعريفات الحساسات ودمج الاتجاه (مرشح Madgwick)، وتتبعها ملفات `ICM_20948_*` و`AK09916_*` و`ICM_42627.h` |
| `HTTPClient`، `ClientWIFI`، `WifiUDP`، `WifiHTTP` | عميل Wi-Fi |
| `CellSIMCOM`، `CellUDP`، `CellHTTP` | أوامر AT لمودمات SIMCom |
| `Task`، `Mutex` | غلاف FreeRTOS. ‏`Mutex` غير مستخدم في telelogger |
| `ble_spp_server.c` | خادم GATT |

### الرسومات والمكتبات الأخرى

التطبيق يستخدم `firmware_v5/telelogger` فقط.

| المجلد | الوصف |
|---|---|
| `firmware_v5/datalogger` | مسجّل SD مع BLE وHTTP. عُدّل محلياً، وفيه أقواس غير متوازنة |
| `firmware_v5/can_sniffer` | تنصت على CAN. **يرسل طلب مسح أكواد UDS ‏(`14 FF 00`) عند الإقلاع** (`can_sniffer.ino:39-45`) |
| `firmware_v5/j1939_monitor` | مراقبة J1939، للطراز H |
| `firmware_v5/simple_obd_test` | قراءة RPM والسرعة، مضبوط على KW1281 |
| `firmware_v5/simple_gps_test` | اختبار مستقبل GNSS |
| `firmware_v5/mpu9250test` | اختبار MPU-9250 مع عارض Processing |
| `firmware_v5/sim5360test`، `sim7600test` | اختبار HTTPS عبر المودم |
| `firmware_v5/uart_forward` | جسر UART بين USB والمعالج المساعد |
| `firmware_v4/*` | ‏ONE القديم (AVR): ‏`datalogger`، ‏`emu327`، ‏`esp8266test`، ‏`sim5360test`، ‏`telelogger`، ‏`traccar_client_sim5360`، ‏`updater` |
| `firmware_v3/*`، `firmware_v2`، `firmware` | مسجّلات Arduino أقدم، ومحوّل OBD إلى I2C |
| `ESPRIT/*` | أمثلة لوحة Esprit ومكتبات `OBD2UART` و`SH1106` و`WebSocket` |
| `server/teleserver` | خادم Freematics Hub بلغة C |
| `libraries/FreematicsONE` | مكتبة ONE القديم |
| `libraries/FreematicsOLED`، `libraries/TinyGPS` | شاشة OLED، ومحلل NMEA مستقل |
| `libraries/httpd` | خادم MiniWeb المستخدم عند تفعيل `ENABLE_HTTPD` |

داخل `telelogger` أيضاً: `dashboard/` (صفحة تعرض مخرجات المنفذ التسلسلي لأداة المصنّع)، و`config.xml` و`Kconfig.projbuild` (لأدوات بناء بديلة)، و`telelogger.bin` (صورة قديمة من المصنّع لا تحوي أوامر v2).

### الملفات في جذر المشروع

`FreematicsOBD.cpp/.h` و`ble_spp_server.c/.h` في الجذر **نسخ قديمة غير مستخدمة** من الالتزام الأول (`3e80463`)، ولم تتغير بعده. لا يشير إليها أي بناء.

| الملف | الأسطر المختلفة عن المكتبة | ما ينقصها |
|---|---|---|
| `FreematicsOBD.cpp` | 218 | كل كود الكشف وتفريغ UART |
| `FreematicsOBD.h` | 26 | إعلانات 5.2.0، وفيها `OBD_TIMEOUT_LONG` ‏10s بدل 30s |
| `ble_spp_server.c` | 44 | تقسيم الردود، إعادة MTU، تفريغ الطابور |
| `ble_spp_server.h` | 4 | `ble_get_mtu` و`ble_is_connected` |

### مجلدات الفيرموير المساندة

**`firmware_patch/`**: رقعة أوامر DTC الأولى ووصفها. أصبحت تاريخية لأن الكود الحالي تجاوزها (أضيف `02` وحارس `ERR:MOVING`). كما أن بادئات الجزء الأخير من ملف الرقعة غير سليمة. ويحتوي `firmware_patch/README.md:32` على عنوان خادم الإنتاج.

**`firmware_release/`**:

| البناء | حجم `firmware.bin` | الغرض |
|---|---|---|
| `telelogger-5.1.0-rollback` | 1,518,272 | الرجوع إلى ما قبل الكشف |
| `telelogger-5.2.0` | 1,530,208 | أول إصدار للكشف |
| `telelogger-5.2.1` | 1,530,400 | للرجوع |
| `telelogger-5.3.0` | 1,534,400 | المثبّت على الجهاز: الأبواب والأضواء |

كل مجلد يحوي `bootloader.bin` و`partitions.bin` و`boot_app0.bin` و`SHA256SUMS`. جدول الأقسام: `nvs` عند 0x9000، ‏`otadata`، ‏`app0` بحجم 3MB، ‏`spiffs`. السكربت `flash_backup.sh` يقرأ الفلاش على قطع 128KB مع 10 محاولات لكل قطعة، ولا يكتب على الجهاز.

**`platform_snippets/`**: مقتطفان لأذونات Bluetooth في Android وiOS للنسخ اليدوي، ولا يدخلان في البناء.

### اختبارات المضيف

`firmware_tests/run_tests.sh` يترجم `FreematicsOBD.cpp` الحقيقي والكتل المعلّمة `host-test-extract` من `telelogger.ino`، ويشغّلها مع معالج مساعد ومركبة محاكَيين (`fake_coprocessor.h`) وزمن افتراضي.

| الملف | الاختبارات | التغطية |
|---|---|---|
| `obd_tests.cpp` | 38 | تصنيف الردود، ترتيب المحاولات، مهل K-Line، ممر التوافق، تفريغ الردود المتأخرة |
| `engine_tests.cpp` | 20 | الجدولة والتباعد، الحفظ في NVS، الاستعادة، الإلغاء، ردود أوامر الكشف |

النتيجة الموثقة: 219 و246 فحصاً دون فشل (`FIRMWARE_MODIFICATIONS.md` §54)، ولم تُعَد هنا. **غير مغطى:** معالج الأوامر العام، التمرير، UDS، ‏`readDTC` و`getVIN`، ‏BLE، السكون، ‏GNSS، ‏MEMS، ‏SD، والشبكة.

<a id="s14"></a>

## 14. معمارية الذكاء الاصطناعي

### الخلاصة المعمارية

1. التطبيق لا يستدعي أي نموذج لغوي مباشرة. لا توجد في `lib/` ولا `pubspec.yaml` ولا `android/app/src` أي حزمة أو عنوان أو مفتاح لـ Gemini أو غيره؛ وكل ذكر لـ Gemini في `lib/` يقع في التعليقات.
2. كل نتيجة ذكية تصل من خادم المشروع عبر مسارين منفصلين في الكود: `DtcAnalysisService` (مسار `POST /api/analyze/dtc`) و`HealthBackendApi` (كل ما تحت `health/vehicles/{v}/...`).
3. للتطبيق طبقة محلية حتمية (قواعد وجداول، ليست ذكاءً اصطناعياً) تعمل بلا شبكة: `DtcAlertClassifier` و`DtcComponentGuide` و`RelatedFaultsAnalyzer` و`HealthAnalysisEngine`، وهي البديل عند غياب الخادم.
4. وثائق المشروع تصف واجهات المساعد والتحليل متعدد الجلسات ودرجة الصحة بأنها «غير منشورة» على الخادم (`AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md:3`، `AI_DIAGNOSTICS_FRONTEND_CHANGES.md:5`). واجهة التطبيق مكتملة ومختبرة بخادم محاكى فقط.

### جرد الميزات الذكية

| الميزة | الاسم التقني | المشغّل | واجهة الخادم | التخزين |
|---|---|---|---|---|
| تحليل دفعة أكواد بعد الفحص | `AppController.analyzeDtcCodes` | تلقائي بعد كل فحص أكواد أو فحص شامل أو تغيّر في الفحص الدوري، ويدوي بزر «إعادة تحليل الأكواد» | `POST /api/analyze/dtc` | الذاكرة (`_dtcAnalysis`) + حقل `dtcAnalysis` في جلسة الفحص المحلية |
| تحليل كود واحد مُدخل يدوياً | `FaultDetailsScreen._load` | فتح تفاصيل كود غير موجود في آخر فحص | نفس المسار، `trigger: manual_lookup` | حالة الشاشة فقط |
| تحليل أكواد سجل محفوظ على الخادم | `DiagnosticRecordDetailsScreen._analyze` | زر «تحليل أكواد الأعطال» | نفس المسار ثم تحديث السجل البعيد | السجل على الخادم (`updateScanAnalysis`) |
| إكمال الشروحات الناقصة قبل PDF | `DtcAnalysisService.completeCodes` | إنشاء تقرير PDF | نفس المسار للأكواد الغائبة أو الفاشلة فقط | `_dtcAnalysis` |
| بطاقة العطل المختصرة (خطورة، مكوّن، خطوة تالية) | `DTCAnalysisResponseMapper` ← `DiagnosticFaultCard` | عرض الأعطال | لا شيء مباشر | لا شيء |
| الأعطال المترابطة | `RelatedFaultsAnalyzer` | عرض قائمة الأعطال | `relatedFaults` اختياري من الرد نفسه | لا شيء |
| التحليل متعدد الجلسات | `AppController.submitMultiSessionAnalysis` | يدوي بعد المعاينة | `POST .../analysis/multi-session` و`GET .../analysis/{id}` | `SharedPreferences`: ‏`multi_analysis_v1.<vehicleId>` (آخر 10) |
| تحليل السجل بالذكاء الاصطناعي | `RecordAiAnalysisService` | زر «تحليل السجل بالذكاء الاصطناعي» | **لا يوجد** — المحوّل الافتراضي يرمي «غير متاح» | لا شيء |
| المساعد الذكي | `VehicleAssistantController` | تبويب المساعد، شريط الرئيسية، أزرار «اسأل AI» | 14 مساراً تحت `.../assistant/` | الخادم؛ على الجهاز في الذاكرة فقط |
| الأسئلة المقترحة | `loadSuggestions` + `localSuggestions` | فتح الصفحة الرئيسية للمساعد | `GET .../assistant/suggestions` | الذاكرة |
| درجة الصحة من الخادم | `refreshRemoteHealthScore` / `evaluateRemoteHealthScore` | اختيار مركبة، زر التحديث، وبعد حفظ فحص على الخادم يدوياً | `GET .../health-score`، `GET .../health-score/history`، `POST .../health-score/evaluate` | الذاكرة |
| نطاقات وحدود حساسات مقترحة | `_maybeFetchAiReference` | اختيار مركبة بلا مواصفات مصنّع | `POST .../sensor-reference/suggest` و`aiSuggested` من `GET .../alert-thresholds` | `SharedPreferences`: ‏`vehicle_monitoring_v1.ai_reference` |

ملاحظة: الوثائق لا تنسب درجة الصحة إلى نموذج لغوي؛ `AI_DIAGNOSTICS_FRONTEND_CHANGES.md` §8 يذكر أن الدرجة «بلا نص مولّد». أُدرجت هنا لأنها تستعمل النماذج نفسها في `backend_analysis.dart`. ومسار `sendcoomend` الموصوف في `FRONTEND_API_REVIEW.md:37` لم يعد موجوداً في `lib/`.

### مخطط تكامل الذكاء الاصطناعي

```mermaid
flowchart TB
  subgraph APP["التطبيق"]
    ECU["نتائج الفحص والقراءات الحية والسجل"]
    AC["AppController"]
    CTX["DtcAnalysisContext"]
    AGG["buildMultiSessionPayload"]
    ACB["AssistantContextBuilder"]
    VAC["VehicleAssistantController"]
    DAS["DtcAnalysisService"]
    HBA["HealthBackendApi"]
    MAP["DTCAnalysisResponseMapper"]
    LOCAL["DtcAlertClassifier + DtcComponentGuide + RelatedFaultsAnalyzer"]
    UI["DiagnosticFaultCard / AiAnalysisScreen / AssistantConversationScreen / RemoteHealthScoreCard"]
    MON["MonitoringSettings (حدود مقترحة بعد تقييدها)"]
  end
  subgraph SRV["الخادم (خارج المستودع)"]
    DTC["/api/analyze/dtc"]
    HV["/api/health/vehicles/{v}/..."]
    LLM["Gemini حسب الوثائق"]
  end
  ECU --> AC
  AC --> CTX --> DAS --> DTC
  AC --> AGG --> HBA
  AC --> ACB --> VAC --> HBA --> HV
  DTC -.-> LLM
  HV -.-> LLM
  DAS --> MAP
  LOCAL --> MAP --> UI
  HBA --> UI
  HBA --> MON
```

الخطوط المتقطعة موثّقة فقط ولا يثبتها كود هذا المستودع.

### حدود المسؤولية: التطبيق والخادم

| المجال | التطبيق (مؤكد بالكود) | الخادم (حسب الوثائق فقط) |
|---|---|---|
| استدعاء النموذج والمفاتيح | لا شيء | استدعاء Gemini وحفظ المفتاح |
| الـ prompts | نصوص أسئلة جاهزة تملأ مربع الكتابة | كل تعليمات النظام والمخططات |
| جمع الأدلة | اختيار السجلات المحلية، بناء المعرّفات والملخصات، منع خلط المركبات | استرجاع بقية السجلات وترتيبها وتقليصها |
| الخطورة | تصنيف محلي فوري، ومنع تخفيض الحرج محلياً | خطورة النموذج وحد أدنى للسلامة |
| تخزين المحادثات | لا شيء على القرص | كامل المحادثات والرسائل |
| منع التكرار | توليد `requestId` و`Idempotency-Key` وإعادة الجسم نفسه | مقارنة المفتاح والجسم وإرجاع النتيجة الأصلية |
| ملكية المركبة | رفض أي رد تختلف فيه `vehicleId`/`conversationId` | التحقق الفعلي من المالك؛ ومصرّح بأنه غير موجود لعدم وجود تسجيل دخول (`AI_DIAGNOSTICS_FRONTEND_CHANGES.md` §9) |
| الإجراءات المقترحة | قائمة سماح وتحقق وتأكيد وفتح شاشة | اقتراح النوع والمعاملات |
| التحقق من مخرجات النموذج | تحليل متسامح، اختصار، وحذف نصائح غير مناسبة | المخطط والتصحيح والتحقق من المراجع |

### Gemini: ما يثبته الكود وما لا يثبته

| السؤال | النتيجة |
|---|---|
| هل يستدعي التطبيق Gemini مباشرة؟ | لا. لا مضيف ولا حزمة ولا مفتاح في الكود |
| هل يثبت كود التطبيق أن الخادم يستخدم Gemini؟ | لا. توجد تعليقات فقط، مثل `lib/models/fault_insight.dart:294` و`lib/services/health_backend_api.dart:15` و`lib/controllers/app_controller.dart:5106` |
| هل يميّز التطبيق اسم النموذج في أي رد؟ | حقل `model` النصي يُحفظ ضمن اقتراح النطاقات (`lib/services/monitoring_settings.dart:175`) ولا يُعرض ولا يُستعمل. `promptVersion` غير مقروء إطلاقاً |
| ما مصدر الادعاء إذن؟ | `AI_DIAGNOSTICS_FRONTEND_CHANGES.md` §9 ينسب إلى فريق الخادم استعمال نموذج من عائلة Gemini عبر حزمة Node، مع تصريح الوثيقة نفسها بأن الاختبار جرى بلا استدعاءات حقيقية |

### الـ prompts: الموجود في التطبيق والموجود في الوثائق

**في التطبيق:** لا توجد تعليمات نظام ولا قوالب موجّهة للنموذج. الموجود نصوص أسئلة للمستخدم، تُملأ في مربع الكتابة عبر `takePrefill()` ولا تُرسل إلا بضغط زر الإرسال:

| الموضع | `source` المرسل | المرفقات التلقائية |
|---|---|---|
| قائمة الأعطال `lib/screens/faults_screen.dart:289` | `faults_list` | الأعطال الحالية + التقرير الحالي |
| إطار التجميد `lib/screens/faults_screen.dart:738` | `freeze_frame_details` | إطارات التجميد |
| تفاصيل العطل `lib/screens/fault_details_screen.dart:182` | `dtc_details` | الكود + إطاراته |
| الفحص الشامل `lib/screens/diagnostic_scanner_screen.dart:264` | `diagnostic_scanner` | التقرير + الأعطال + الإطارات |
| سجل الفحوص `lib/screens/vehicle_diagnostic_history_screen.dart:80` | `vehicle_health_history` | أحدث 5 جلسات |
| تفاصيل جلسة `lib/screens/vehicle_diagnostic_history_screen.dart:509` | `diagnostic_session_details` | الجلسة |
| البيانات الحية `lib/screens/live_data_screen.dart:146` و`:1757` | `live_data_dashboard` / `sensor_details` | لقطة آنية / ملخص الحساس وسجله |
| خط الأساس `lib/screens/baseline_screen.dart:44` | `vehicle_health_baseline` | خط الأساس + ملخص الجلسة الحية |
| درجة الصحة `lib/screens/health_screen.dart:170` | `vehicle_health_score` | الدرجة + خط الأساس |
| الرحلات `lib/screens/trips_screen.dart:684` | `trip_details` | الرحلة |
| مركز التقارير `lib/screens/reports_center_screen.dart:438` | `pdf_reports` | التقرير الحالي |
| نتيجة التحليل `lib/screens/ai_analysis_screen.dart:892` | `ai_analysis` | معرّف التحليل |
| الصيانة `lib/screens/home_widgets/vehicle_overview.dart:495` | `maintenance_center` | البند، أو الخطة كاملة + 5 سجلات |
| التنبيهات `lib/screens/home_widgets/vehicle_overview.dart:549` | `notifications` | التنبيه |
| الرئيسية | `home_quick_bar`، `vehicle_dashboard`، `navigation_tab`، `assistant_home` | لا شيء |

ومعها «اشرح إجابتك السابقة بالتفصيل.» خلف زر «اشرح أكثر» (`lib/widgets/assistant_components.dart:110`)، والأسئلة المحلية في `localSuggestions`.

**في الوثائق فقط:** `AI_DIAGNOSTICS_AND_ASSISTANT_BACKEND_REQUIREMENTS.md` §6 يحوي `PROMPT_CORE` و`PROMPT_DTC_SINGLE` و`PROMPT_DTC_MULTIPLE` و`PROMPT_ASSISTANT_CONCISE/DETAILED` و`PROMPT_HEALTH` و`PROMPT_HISTORY` و`PROMPT_SAVED_RECORD` وغيرها كمواصفة مقترحة. لا يحمّلها التطبيق ولا يرسلها، ولا يمكن من هنا معرفة ما اعتمده الخادم منها. الوثيقة اللاحقة تذكر أن `PROMPT_HEALTH` و`PROMPT_SAVED_RECORD` و`PROMPT_HISTORY` لم تُبنَ.

### تحليل أكواد الأعطال

**الملفات:** `lib/services/dtc_analysis_service.dart`، `lib/models/dtc_analysis.dart`، `lib/models/dtc_analysis_context.dart`، `lib/models/fault_insight.dart`، `lib/services/dtc_analysis_response_mapper.dart`، `lib/services/dtc_component_guide.dart`، `lib/services/related_faults_analyzer.dart`، `lib/services/concise_text.dart`، و`lib/controllers/app_controller.dart:1873-2132`.

```mermaid
flowchart TD
  A["فحص أكواد / فحص شامل / تغيّر في الفحص الدوري"] --> L["تنبيه محلي فوري للحرج<br/>DtcAlertClassifier"]
  A --> B["analyzeDtcCodes"]
  B --> C["buildDtcAnalysisContext + signature"]
  C --> D{"طلب جارٍ بالبصمة نفسها؟"}
  D -- "نعم" --> D1["انتظار النتيجة المشتركة"]
  D -- "لا" --> E{"نتيجة محفوظة بالبصمة نفسها وبلا force؟"}
  E -- "نعم" --> E1["إعادة استعمالها بلا شبكة"]
  E -- "لا" --> F["DtcAnalysisService.analyzeCodes"]
  F --> G{"كل الأكواد غير صالحة الصيغة؟"}
  G -- "نعم" --> G1["نتيجة محلية: رمز العطل غير صالح"]
  G -- "لا" --> H["POST /api/analyze/dtc بالأكواد والأدلة"]
  H -- "413" --> H1["بلا إطارات وسجل وقراءات ثم الأكواد وحدها"]
  H -- "400 أو 422" --> H2["الأكواد وحدها مرة واحدة"]
  H -- "502/503/504/429 أو شبكة" --> X["DtcAnalysisException"]
  H -- "2xx" --> I["التحقق من vehicleId وإسقاط أكواد لم تُطلب"]
  H1 --> I
  H2 --> I
  I --> J["تنبيه الحرج من الخادم"]
  I --> K["_dtcAnalysis + إلحاق بجلسة الفحص"]
  K --> M["DTCAnalysisResponseMapper"]
  X --> M2["إرشاد محلي مع عبارة «غير متاح مؤقتاً»"]
  L -.-> M
  M --> N["DiagnosticFaultCard"]
  M2 --> N
```

#### خطوات العمل

1. ينتهي الفحص فتُحدَّث `scannedDtcs`، ثم يُنادى `analyzeDtcCodes(codes, scanId, vehicleId, trigger)` دون انتظار، فلا يتأخر عرض الأكواد. المواضع: `lib/controllers/app_controller.dart:1480` (فيرموير v1)، `:4071` (v2)، `:4218` (شامل)، و`lib/controllers/app_controller_monitoring.dart:668` (دوري).
2. تُحسب `signature`: الأكواد + حالاتها ووحداتها + `failureType` + إطارات التجميد + المركبة. القراءات الحية مستثناة عمداً كي لا يتكرر الطلب كل ثانية (`lib/models/dtc_analysis_context.dart:94`).
3. طلب بالبصمة نفسها يُنتظر؛ ونتيجة سابقة بالبصمة نفسها تُستعمل ما لم يُمرَّر `force`.
4. `_dtcAnalysisSeq` يمنع نتيجة أقدم من استبدال أحدث، وتغيّر المركبة يُسقط النتيجة.
5. بعد النجاح: `_postCriticalFaultAlerts` ثم `_attachAnalysisToLatestDtcScan`.

#### ما يُرسل

| الحقل | المصدر | الشرط |
|---|---|---|
| `codes` | أكواد صالحة فريدة بحروف كبيرة، حتى 100 | دائماً. الصيغة `^[PCBU][0-3][0-9A-F]{3}$`؛ غيرها لا يُرسل |
| `schemaVersion` | `2` | مع السياق |
| `responseStyle` | `concise` ثابتة | مع السياق |
| `language` | `ar` افتراضياً | مع السياق؛ لا يمرّرها `buildDtcAnalysisContext` |
| `vehicleId` | `vehicle:<id>` | مركبة مختارة |
| `trigger` | `comprehensive_scan` أو `automatic_monitoring` أو `manual_lookup` | غائب في قراءة الأكواد العادية |
| `vehicle` | `make`, `model`, `year`, `engineCode`, `displacementL`, `cylinders`, `fuelType`, `transmission`, `odometerKm` | الموجود فقط |
| `observations[]` | `observationId` = ‏`CODE\|ECU`، `code`, `module`, `moduleName`, `statuses`, `failureTypes` | للأكواد المطلوبة |
| `freezeFrames[]` | إطارات الأكواد المطلوبة أو بلا كود مسبب | عند وجودها |
| `liveReadings[]` | حتى 12 من: دوران، سرعة، حرارة، حمل، STFT، LTFT، MAF، MAP، ضغط وقود، بطارية، هواء السحب، خانق | عمرها أقل من 12 ث (`liveStaleAfter`) |
| `history[]` | `firstSeenAt`, `lastSeenAt`, `occurrenceCount`, `reappearanceCount`, `returnedAfterClear` | إن وُجد سجل |

**المستبعد عمداً:** رقم الهيكل، الموقع، اسم المركبة، وأي بيانات شخصية. يغطي ذلك الاختبار «sends only the evidence of the requested codes, never a VIN».

#### المهلة والأخطاء

المهلة 90 ثانية لكل محاولة، وقد يصل الطلب الواحد إلى أربع محاولات متتالية في أسوأ مسار (كامل، مخفف، أكواد، أو إعادة 400/422). لا ترويسة مصادقة ولا `Idempotency-Key` في هذه الخدمة، والعنوان ثابت في `lib/services/dtc_analysis_service.dart:74`.

| الحالة | `DtcAnalysisErrorKind` | السلوك |
|---|---|---|
| 503 أو 502 أو `ANALYSIS_UNAVAILABLE` | `unavailable` | «غير متاح مؤقتاً»؛ رسالة الخادم تُعرض حتى 200 حرف |
| 504 أو `ANALYSIS_TIMEOUT` أو مهلة محلية | `timeout` | زر إعادة |
| 429 | `busy` | زر إعادة؛ لا تُقرأ `Retry-After` هنا |
| 400 / 422 | `rejected` | بعد إعادة الأكواد وحدها؛ النص التقني لا يُعرض. نجاح الإعادة يضبط `_contextRejected` فلا يُرسل السياق لبقية عمر الخدمة |
| 413 | `payloadTooLarge` | بعد التخفيف على مرحلتين |
| شبكة | `network` | زر إعادة |
| JSON غير صالح | `invalidResponse` | رسالة |
| `vehicleId` مختلف | `otherVehicle` | لا يُعرض التحليل |
| 200 مع `analysis_failed` وبلا أكواد ناجحة | `unavailable` | توافق مع الشكل القديم |

#### بنية الرد

`DtcAnalysisResult`: ‏`success`, `status`, `title`, `description`, `totalFaults`, `codes`, `faults`, `relatedFaults`, `vehicleId`. إن غاب `success` استُنتج من `status`.

`DtcFault` (كل حقوله عدا `code` قابلة للغياب): القديمة `category`, `type`, `nameEn`, `title`, `description`, `system`, `meaning`, `severity`, `severityPercentage`, `severityExplanation`, `possibleCauses`, `possibleSymptoms`, `diagnosticSteps`, `solutions`, `status`, `confidence`؛ والمنظّمة `observationId`, `module`, `statuses`, `summary`, `severityReason`, `likelyCauses`, `suspectedComponents[{name,reason}]`, `nextAction{type,text}`, `repairAction`, `replacementCondition`, `evidenceIds`, `safetyNote`. الحقل `evidenceIds` يُحفظ ولا يُعرض في أي واجهة.

`faultForObservation` يربط التحليل بالملاحظة بالترتيب: المعرّف، ثم الوحدة نفسها، ثم تحليل عام بلا وحدة. تحليل منسوب لوحدة أخرى لا يُعرض (`lib/models/dtc_analysis.dart:283`).

#### من الرد إلى البطاقة

`DTCAnalysisResponseMapper.mapFault` ينتج `FaultInsight`. ترتيب المصادر لكل حقل: المنظّم من الخادم، ثم اختصار الحقل القديم، ثم الإرشاد المحلي.

| الحقل | الحد | القاعدة |
|---|---|---|
| الملخص | جملتان / 160 حرفاً | `summary` ← `meaning` ← `description`، مع حذف مقدمات مثل «يشير هذا الكود إلى» |
| الأسباب | 2 × ‏90 حرفاً | `likelyCauses` ← `possibleCauses` ← الدليل المحلي |
| المكوّنات المشتبه بها | 2 × ‏60 حرفاً | الخادم ← الدليل المحلي |
| الخطوة التالية | 130 حرفاً | «أوقف بأمان» المحلية تسبق أي اقتراح للأعطال الحرجة محلياً |
| الاستبدال | 130 حرفاً | يُضاف شرط «فقط بعد أن يؤكد الفحص تلفه» إن غاب الشرط |
| سبب الخطورة | 120 حرفاً | جملة واحدة |
| ملاحظة السلامة | بلا اختصار | نص الخادم أو عبارة محلية للحرج |

تُحذف من الخطوات والإصلاحات النصوص التي تحوي أسعاراً أو أرقام قطع أو تنظيفاً لمكوّن لا يُنظَّف (حساس أكسجين، محوّل حفاز، وحدة تحكم، وسائد هوائية). الحذف يعمل بتعابير نمطية، وهو يخص البطاقة فقط؛ قوائم `solutions` و`diagnosticSteps` الأصلية تبقى معروضة كاملة في شاشة التفاصيل.

#### الخطورة

| المستوى `FaultSeverityLevel` | من النص | من النسبة إن غاب النص |
|---|---|---|
| `critical` | critical، حرج | ‏≥ 85 |
| `high` | severe، high، خطير، عال | ‏≥ 70 |
| `warning` | medium، moderate، متوسط | ‏≥ 40 |
| `info` | low، minor، منخفض، بسيط | أقل من 40 |
| `unknown` | غير ذلك | لا نسبة |

نسبة 85 فأكثر حرجة مهما كان النص، والتصنيف المحلي الحرج لا يُخفَّض (`lib/services/dtc_analysis_response_mapper.dart:199`). حالة الكود (دائم/معلّق) لا ترفع الخطورة وحدها. `AppController.isCriticalFault` يطبق القاعدة نفسها للتنبيهات.

#### الإرشاد المحلي والعلاقات

`DtcComponentGuide` يحوي 31 عائلة أنماط بالعربية والإنجليزية (اشتعال خاطئ، خليط، MAF، MAP، تبريد، أكسجين، حفاز، EVAP، EGR، جهد، ناقل حركة، ABS، وسائد، شبكة…)، وبدائل عامة حسب حرف الكود. أكواد الصانع لا تُعطى مكوّناً ولا معنى. `RelatedFaultsAnalyzer` يطبق تسع قواعد موثقة (مثل `P0562` مع `U0xxx`، والاشتعال الخاطئ مع الخليط الفقير أو الحفاز)، ويعرض مجموعتين كحد أقصى، ويقبل علاقات الخادم إن كانت كل أكوادها موجودة فعلاً.

### التحليل متعدد الجلسات

**الملفات:** `lib/services/multi_session_aggregator.dart`، `lib/controllers/app_controller.dart:5054-5316`، `lib/screens/ai_analysis_screen.dart`، النماذج في `lib/models/backend_analysis.dart`.

**خطوات العمل:** اختيار 2–20 جلسة، ثم «معاينة ما سيُرسل»، ثم الإرسال. الاختيار نفسه يعيد استعمال `requestId` نفسه (`msa-…`). إن كان الرد معلّقاً يُستعلم بفواصل 3 ثم 6 ثم 12 ثم 20 ثانية حتى 3 دقائق. «إيقاف المتابعة» يوقف الاستعلام محلياً فقط ولا يلغي الطلب على الخادم، و«استئناف متابعة التحليل» يتابع بالمعرّف.

**الحمولة** (`schema: multi_session_analysis_request.v1`):

| القسم | المحتوى |
|---|---|
| الجذر | `requestId`, `vehicleId`, `language` (تبقى `ar`) |
| `vehicle` | `vehicleId`, **`vin`**, `vehicle_name`, `make`, `model`, `year` |
| `selection` | عدد الجلسات والناجح منها، المعرّفات، الفترة، `spanDays`, `odometerSpanKm` |
| `sessions[]` | التوقيت والنوع والحالة، العداد ومصدره، الفيرموير، البروتوكول، MIL، الأكواد بحالاتها، `ecuDtcs`, `freezeFrames`, `systems`, `ecus`, `monitorTests`، الجاهزية، `sinceClear`, `liveSnapshot`، جهد المحوّل، `dataCoverage`, `unavailable`, **`userNotes`** كما كتبها المستخدم، و`dtcAnalysisSummary` (كود وعنوان وخطورة) |
| `timeline[]` | لكل كود: أول وآخر ظهور، الحضور في كل جلسة قُرئت أكوادها، مرات العودة، الحالات، الوحدات، والصيانات التي ظهر قبلها وبعدها |
| `maintenance[]` | صيانات ضمن الفترة: النوع والعنوان والوصف والقطع والتحقق |
| `dtcLifecycle[]` | سجل دورة حياة الأكواد الواردة في الخط الزمني |

جلسة لم تُقرأ أكوادها تُعلَّم `codesObserved: false` فلا يُعدّ غياب الكود زوالاً. لا تُرسل الردود الخام لوحدات التحكم. **خلافاً لبقية الميزات يُرسل هنا رقم الهيكل**، ونص المعاينة يصرّح بذلك (`lib/screens/ai_analysis_screen.dart:1455`).

**الرد** `MultiSessionAnalysisResult`: ‏`analysisId`, `status`, `summary`, `overallConfidence`, `relatedFaults` (مع `causalityConfirmed`)، `rootCauses` (ترجيح `possible`/`likely`/`confirmed`، أدلة، فحوص تحقق)، `recurringFaults`, `sensorDegradation`, `repairPriorities`, `recommendedTests`, `futureRisks`, `limitations`, `disclaimer`, `sessionIds`. القسم الغائب يُسجَّل في `missingSections` وتُعرض النتيجة «جزئية»؛ والثقة خارج 0..1 تصبح `null`. لا تُرقّى فرضية إلى «مؤكد» إلا بإعلان الخادم.

**التخزين:** آخر 10 نتائج مكتملة لكل مركبة على الجهاز. `listAnalyses` في `HealthBackendApi` غير مستعمل، فنتائج أُنجزت على جهاز آخر لا تظهر. `deleteCachedMultiAnalysis` و`clearMultiAnalysisMessages` بلا مستدعٍ في الواجهة.

### تحليل السجل المحفوظ (`RecordAiAnalysisService`)

الواجهة والحالات والاختبارات موجودة، لكن الخدمة المحقونة افتراضياً هي `UnavailableRecordAiAnalysisService` (`lib/screens/vehicle_diagnostic_history_screen.dart:255`)، ولا يمرّر أي موضع في التطبيق خدمة أخرى. الضغط على الزر يعرض دائماً «غير متاح حالياً؛ يلزم ربط خدمة الخلفية أولاً». أي أن متطلب `ai_car.md` منفذ كهيكل واجهة فقط. `RecordAiAnalysisRequest` يأخذ نسخة كاملة من السجل (وتشمل رقم الهيكل والردود الخام إن وُجدت)، فيلزم تنقيتها قبل كتابة محوّل فعلي. زر «تحليل أكواد الأعطال» في الشاشة نفسها ميزة مختلفة وعاملة عبر `/api/analyze/dtc`.

### المساعد الذكي للمركبة

**الملفات:** `lib/services/vehicle_assistant_controller.dart` (الحالة والطلب)، `lib/services/assistant_context_builder.dart` (المرفقات والاقتراحات)، `lib/controllers/app_controller_assistant.dart` (ربط البيانات)، `lib/models/ai_assistant.dart` (العقد)، قسم المساعد في `lib/services/health_backend_api.dart:866-1502`، والواجهة في `vehicle_assistant_screen.dart` و`assistant_navigation.dart` و`assistant_components.dart`.

#### الواجهات المستعملة

كلها تحت `health/vehicles/{v}/assistant/` وتشترط HTTPS.

| الدالة | الطريقة والمسار | ملاحظات |
|---|---|---|
| `createAssistantConversation` | `POST conversations` | المفتاح `conv-<requestId>`؛ العنوان أول سطر من السؤال حتى 60 حرفاً |
| `listAssistantConversations` | `GET conversations?limit&offset&q` | 20 لكل صفحة؛ رفض البحث يحوّله إلى بحث محلي |
| `getAssistantConversation` | `GET conversations/{c}` | يتحقق من المعرّف |
| `renameAssistantConversation` | `PATCH conversations/{c}` | حتى 120 حرفاً |
| `deleteAssistantConversation` | `DELETE conversations/{c}` | نهائي، بعد حوار تأكيد |
| `listAssistantMessages` | `GET conversations/{c}/messages` | 50 لكل صفحة، الأحدث أولاً |
| `sendAssistantMessage` | `POST conversations/{c}/messages` | 200 مكتمل أو 202 معلّق؛ مهلة 120 ث |
| `streamAssistantMessage` | `POST conversations/{c}/messages/stream` | SSE |
| `regenerateAssistantMessage` / `streamRegenerate…` | `POST messages/{m}/regenerate[/stream]` | بلا `responseMode` |
| `submitAssistantFeedback` | `POST messages/{m}/feedback` | مفتاح مشتق من المحتوى |
| `getAssistantSuggestions` | `GET suggestions` | |
| `getAssistantRequest` | `GET requests/{r}` | الاستطلاع |
| `cancelAssistantRequest` | `POST requests/{r}/cancel` | يُهمل فشله |

إعادة المحاولة التلقائية لغير البث: محاولتان إضافيتان بعد 1 ث و2 ث لأخطاء الشبكة والمهلة و408 و429 و5xx، مع احترام `Retry-After` حتى 30 ث.

#### تسلسل طلب المساعد

```mermaid
sequenceDiagram
  participant U as "المستخدم"
  participant S as "AssistantConversationScreen"
  participant C as "VehicleAssistantController"
  participant A as "HealthBackendApi"
  participant B as "الخادم"
  U->>S: كتابة سؤال وإرفاق سجلات
  S->>C: send(text, language, reason)
  C->>C: رسالة محلية + مكان للرد + requestId
  opt محادثة جديدة
    C->>A: createAssistantConversation
    A->>B: POST conversations
  end
  C->>A: streamAssistantMessage
  A->>B: POST messages/stream
  B-->>A: ack ثم status ثم delta(seq)
  A-->>C: نص تدريجي
  B-->>A: message ثم done
  A-->>C: الرد النهائي يستبدل النص المتدفق
  alt مسار البث غير منشور
    C->>A: sendAssistantMessage بالجسم والمعرّف نفسيهما
  else انقطاع أو مهلة
    C->>A: sendAssistantMessage بالجسم والمعرّف نفسيهما
    A->>B: POST messages
    B-->>A: 200 مكتمل أو 202
    loop عند 202 حتى دقيقتين
      C->>A: getAssistantRequest
    end
  else إيقاف من المستخدم
    C->>A: قطع الاتصال ثم cancelAssistantRequest
  end
  C-->>S: notifyListeners
```

#### دورة حياة الطلب

| الجانب | السلوك |
|---|---|
| `requestId` | `req-<وقت>-<تسلسل>-<عشوائي>`، و`regen-…` لإعادة التوليد. يُرسل أيضاً كـ `Idempotency-Key` |
| ثبات الجسم | `AssistantMessageRequest._body` يُبنى مرة واحدة، و`_PendingRequest.payload` يُعاد استعماله عند الإعادة |
| البث | أحداث `ack`, `status`, `delta`, `message`, `error`, `done`. مهلة أول بايت 30 ث، أقصى صمت 45 ث، والمجموع 3 دقائق. الأسطر البادئة بـ `:` نبضات. `delta` بتسلسل مكرر يُتجاهل |
| عودة إلى JSON | 404/405/501 بلا رمز مورد يضبط `_streamingUnsupported` حتى إغلاق التطبيق |
| الاسترداد | إعادة JSON بالمعرّف نفسه، ثم استطلاع بفواصل 2 و3 و5 و8 ث حتى دقيقتين |
| خطأ من الخادم | `retryable: true` يذهب إلى الاسترداد، وغيره فشل نهائي |
| الفشل | قبل الاستلام: الرسالة «تعذّر الإرسال». بعده: الرد `failed` أو `incomplete` مع بقاء النص الجزئي |
| إعادة المحاولة | بالمعرّف والجسم نفسيهما؛ متاحة للطلبات في `_failed` داخل الذاكرة |
| الإلغاء | يقطع الاتصال فعلياً (`http.AbortableRequest`) ويبلغ الخادم ويُبقي النص الجزئي |
| إعادة التوليد | لآخر رد؛ يُستبدل مؤقتاً ويُستعاد عند الفشل |
| التقييم | مفيد / غير مفيد / معلومة غير صحيحة / معلومة ناقصة + تعليق حتى 1000 حرف؛ متفائل ويُتراجع عنه عند الفشل |
| عزل المركبات | `_vehicleEpoch` و`_viewEpoch` يُسقطان أي نتيجة متأخرة. رد بهوية مختلفة يُرفض بـ `CONTEXT_MISMATCH` |

طلب واحد جارٍ في كل وقت. أقصى طول للسؤال 4000 حرف، وأقصى عدد للمرفقات 20، ولقطة حية واحدة فقط.

#### السياق المرسل

الجسم الأساسي: `vehicleId`, `conversationId`, `requestId`, `message`, `language`, `responseMode` (`concise` أو `detailed` حسب صياغة السؤال)، `context`، `liveData`.

`context` يحمل معرّفات حسب النوع: `source`, `diagnosticSessionIds`, `maintenanceRecordIds`, `maintenancePlanItemIds`, `faultReferences`, `freezeFrameReferences`, `sensorReferences`, `liveRecordingIds`, `tripIds`, `analysisIds`, `notificationIds`, `reportIds`, `includeBaseline`, `includeHealthScore`. وما لم يتأكد وجوده على الخادم يُرفق ملخصه في `localRecords[]` مع `syncStatus`.

| المرفق | ما يُرسل في الملخص | حالة المزامنة |
|---|---|---|
| جلسة فحص | الأوقات، النوع، البروتوكول، الأكواد بحالاتها، MIL، الجاهزية، العداد، حتى 10 ميزات غير متاحة | `synced` إن أُكدت في جلسة التطبيق الحالية، وإلا `unknown` |
| كود عطل | الحالة، الوحدة، التواريخ، العدّادات، العودة بعد المسح، وصف حتى 300 حرف | `unknown` دائماً |
| إطار تجميد | القيم كاملة مع PID والوحدة | `unknown` |
| حساس | العدد والأدنى والأعلى والمتوسط وأول وآخر قراءة | `unknown` |
| لقطة حية | حتى 20 قراءة حديثة، ظرف التشغيل، أسماء القديمة المستبعدة؛ ووضع `session` يضيف الأدنى/الأعلى/المتوسط | `localOnly` |
| تسجيل حي | الأوقات وعدد العينات والملخص، بلا عينات | `pending` أو `unknown` |
| سجل صيانة | النوع، العنوان، التاريخ، العداد، القطع، الأكواد، ملاحظات حتى 500 حرف، التحقق | `localOnly` |
| بند صيانة | الحالة والمتبقي والموعد | `unknown` |
| خط الأساس | معرّف مقارنة الخادم، أو حتى 10 بنود أولية | `synced` / `localOnly` |
| تحليل سابق | المعرّف فقط | `synced` |
| رحلة | المدة، المسافة، متوسط السرعة، أقصى حرارة، الوقود، الأكواد، الاكتمال | `pending` أو `unknown` |
| تقرير | الوقت والأكواد وMIL | `unknown` |
| درجة الصحة | معرّف الخادم، أو الدرجة المحلية وحدودها | `synced` / `localOnly` |
| تنبيه | النوع والخطورة والعنوان والنص حتى 400 حرف | `synced` لتنبيهات الخادم |

**المستبعد عمداً:** رقم الهيكل (لا حقل له في أي ملخص)، الموقع ونقاط مسار الرحلات، عينات التسجيلات الخام، الردود الخام، وقراءات أقدم من 12 ثانية. إن لم تُرفق لقطة تُرسل `liveData: {available: false, reason}`. بناء اللقطة لا يرسل أي أمر OBD (عليه اختبار). ما يكتبه المستخدم في السؤال أو الملاحظات يُرسل كما هو بلا كشف لبيانات شخصية.

#### بنية الرد

`AssistantMessage`: ‏`content` بصيغة Markdown، `severity`, `confidenceLevel`, `confidence`, `dataSufficiency`, `dataAsOf`، أقسام مصنّفة بثمانية أنواع معلومات، `sources` بخمسة عشر نوعاً، `suggestedActions`, `followUpQuestions`, `limitations`, `recommendedTests`، و`components` (`dtcs`, `sensors`, `maintenance`, `charts`, `healthSummary`). رسالة بلا معرّف أو دور أو مركبة أو محادثة تُتجاهل. بطاقة العطل تقبل `likelyCause` (90) و`suspectedComponent` (60) و`nextAction` (130) وتُقصّ عند الحد. الحقل `sourceRefs` يُقرأ ولا يُعرض.

#### عرض الرد

`AIResponseCondenser.split` يعرض أولاً حتى 4 جمل أو 3 نقاط و480 حرفاً، والباقي خلف «إظهار المزيد» ثم «التفاصيل والأدلة». ردود حتى 240 حرفاً تظهر كاملة. لا يُخفى أبداً سطر فيه عبارة سلامة أو كود لم يظهر بعد. يُفتح كل شيء تلقائياً عند خطورة `critical` أو عند طلب التفصيل. بطاقات الأعطال كلها وثلاث بطاقات صيانة تظهر دائماً. النسخ يأخذ Markdown الأصلي، و«مشاركة PDF» تمر عبر `generateSectionReport`.

`AssistantMarkdown` عارض خاص بلا حزمة: عناوين وقوائم وجداول وكود واقتباس. الروابط نص غير قابل للفتح والصور لا تُحمّل ولا HTML. لكل كتلة اتجاهها، وأكواد الأعطال معزولة LTR.

#### الإجراءات المقترحة

قائمة سماح ثابتة من 14 نوعاً في `AssistantActionType`: ‏`START_DIAGNOSTIC_SCAN`*، `VIEW_DTC_DETAILS`، `OPEN_DIAGNOSTIC_SESSION`، `VIEW_LIVE_DATA`، `RECORD_SENSOR_DATA`*، `COMPARE_DIAGNOSTIC_SESSIONS`، `VIEW_HEALTH_BASELINE`، `OPEN_MAINTENANCE_SCHEDULE`، `ADD_MAINTENANCE_RECORD`*، `GENERATE_PDF_REPORT`، `OPEN_NOTIFICATION`، `VIEW_SENSOR_HISTORY`، `VIEW_HEALTH_SCORE`، `VIEW_TRIPS`. المعلّمة بنجمة تطلب تأكيداً.

كل إجراء **يفتح شاشة فقط**؛ لا يبدأ فحصاً ولا تسجيلاً ولا يعدّل بيانات. لا يوجد نوع لمسح الأكواد أو إرسال أمر لوحدة تحكم، والنوع المجهول يظهر «غير مدعوم — لم يُنفَّذ». `checkAssistantAction` يتحقق من الصيغة (الكود، معرّف الجلسة `^[A-Za-z0-9._:@\-]{1,128}$`، الحساس `^[a-z0-9_]{1,40}$`) ومن أن السجل للمركبة النشطة. جلسة غير معروفة محلياً يُسمح بفتحها، وتتولى شاشة التفاصيل التحقق من هوية السجل.

#### الاقتراحات

تظهر المحلية فوراً (حتى 8) وتُشتق من: عطل عاد، عطل نشط، صيانة مستحقة، انحراف 10% فأكثر عن خط الأساس، درجة أقل من 60، وتوفر قراءات حية، ثم أسئلة عامة. قائمة غير فارغة من الخادم تستبدلها، وأي فشل يُبقيها بلا رسالة خطأ. الاقتراح المحلي يحمل مرفقاته، واقتراح الخادم بلا مرفقات.

### درجة الصحة من الخادم

تُجلب عند اختيار المركبة وبزر التحديث، وتُطلب إعادة حسابها (`evaluateHealthScore`، مهلة 120 ث) بعد `saveLatestHealthScanToServer` فقط، لا بعد رفع الجلسة عبر صندوق الإرسال. `RemoteHealthScore.hasScore` يتطلب درجة ضمن 0..100 وبيانات كافية؛ غير ذلك تُعرض «بيانات غير كافية» بلا رقم. الأنظمة ذات `supported: false` تُعرض «غير مدعوم/لم يُفحص». الدرجة المحلية منفصلة ومعنونة «تقدير محلي» ومصدرها `HealthAnalysisEngine`. لا تُخزَّن درجة الخادم على الجهاز.

### الحدود المقترحة للحساسات

1. عند اختيار مركبة يُقرأ `GET .../alert-thresholds` مرة في الجلسة. إن حمل `aiSuggested` حُفظ، وإلا إن غابت مواصفات المصنّع يُطلب `sensor-reference/suggest`، ومرة كل 30 يوماً بعد نجاح محفوظ.
2. يُرسل: `vehicleId`, `supportedSensors`, `protocol`.
3. `AlertThresholds.fromAiSuggestion` (`lib/services/local_alert_rules.dart:231`) يقيّد الاقتراح: حرارة التحذير والحرج حتى +5 والارتفاع حتى +6، حرارة الزيت حتى +5، الجهد العالي حتى +0.3، جهد الشحن حتى −0.4، البطارية الساكنة حتى −0.3 و−0.5 للحرج، وحدود الوقود تُتجاهل.
4. الأولوية: المستخدم، ثم الخادم/المصنّع، ثم الذكاء الاصطناعي، ثم العامة. وتُعرض النطاقات موسومة «مقترح بالذكاء الاصطناعي (ليس مواصفات المصنّع)».

### الشاشات والمكوّنات

| الشاشة أو المكوّن | الملف | العناصر | الحالات | RTL/داكن |
|---|---|---|---|---|
| `VehicleAssistantScreen` | `lib/screens/vehicle_assistant_screen.dart:110` | `_OverviewCard`، زر محادثة جديدة، `_SuggestionsCard`، `_ConversationsCard` (بحث، إعادة تسمية، حذف، عرض المزيد)، إخلاء مسؤولية | بلا مركبة، هيكل تحميل، فارغ، `_IssueView` لعشرة أنواع مشكلات | نعم / نعم |
| `AssistantConversationScreen` | `:634` | `_UserBubble`، `_AssistantBubble`، `_ActionsBlock`، `_SourcesBlock`، `_Toolbar`، `_FeedbackSheet`، `_Composer`، ورقة الإرفاق | تحميل، غير موجودة، إرسال، مراحل البث، ناقص، ملغى، فاشل، بيانات غير كافية، بيانات حية غير متاحة | اتجاه لكل نص |
| `AskAssistantButton` / `openVehicleAssistant` | `:57` / `:33` | زر موحّد عادي أو أيقونة | — | نعم |
| `AIAssistantResponseRenderer` | `lib/widgets/ai_assistant_response_renderer.dart:20` | خلاصة + طيّ، ويتذكر حالة الفتح عبر `PageStorage` | مختصر/مفصّل | نعم |
| مكوّنات الرد | `lib/widgets/assistant_components.dart` | `AssistantMetaChips`، `AssistantSectionView`، `AssistantSourceTile`، `AssistantDtcCardView`، `AssistantSensorCardView`، `AssistantMaintenanceCardView`، `AssistantChartView`، `AssistantHealthSummaryView`، `AssistantSendButton`، `AssistantAttachmentChip` | زر الإرسال: جاهز، جارٍ الإرسال، إيقاف، جارٍ الإلغاء | الأرقام LTR |
| `QuickAIConversationBar` | `lib/screens/home_widgets/quick_ai_bar.dart:88` | شريط الرئيسية؛ يفتح محادثة مع تركيز الكتابة، أو تبويب المساعد بلا مركبة | — | نعم / نعم |
| `AiAnalysisScreen` | `lib/screens/ai_analysis_screen.dart:30` | تبويبات «الجلسات» و«النتيجة» و«السابقة»؛ فلاتر تاريخ ونظام وخطورة خلف أيقونة واحدة، جدول مقارنة، معاينة، تقارير PDF | بلا مركبة، تحميل، فارغ، جارٍ، معلّق، فاشل، جزئي، خدمة غير منشورة | عربية فقط / نعم |
| `FaultDetailsScreen` | `lib/screens/fault_details_screen.dart:30` | `_HeaderCard`، `DiagnosticFaultCard`، زر المساعد، `_DtcFaultCards`، `_TechnicalCard`، إخلاء مسؤولية | تحميل، خطأ، غير موجود، فشل الكود | معظم نصوصها عربية فقط |
| `DiagnosticFaultCard` | `lib/widgets/diagnostic_fault_card.dart:112` | `FaultCodeHeader`، `FaultSeverityBadge`، `FaultStatusBadge`، `FaultBriefDescription`، `FaultLikelyCauses`، `SuspectedComponentSection`، `FaultRecommendedAction`، `FaultRepairRecommendation`، `FaultDetailsExpandButton` | `ai`، `loading`، `unavailable`، `local`، `invalidCode` | نعم / نعم، ومختبرة على 320 نقطة وخط ×1.6 |
| `RelatedFaultsSummary` | `:468` | مجموعات مع «ارتباط محتمل غير مؤكد» | تختفي إن فرغت | نعم |
| `RemoteHealthScoreCard` | `lib/widgets/remote_health_score_card.dart:20` | الدرجة، الثقة، التغطية، الأنظمة، العوامل، التوصيات، المنحنى، التقدير المحلي | بلا مركبة، تحميل، غير منشورة، خطأ، بلا درجة، غير كافية | عربية فقط / نعم |

لغة التطبيق مثبتة على العربية في `lib/main.dart:64`، لذلك لا يصل المستخدم إلى النصوص الإنجليزية الموجودة في المكوّنات. لا توجد لقطات أو تحقق بصري ضمن هذا التحليل.

### السلوك عند غياب الخادم

| الميزة | البديل المحلي |
|---|---|
| تحليل الأكواد | الأكواد تبقى معروضة ببطاقة إرشاد محلية ووسم صريح، والتنبيه الحرج يصدر محلياً قبل أي طلب |
| المساعد | لا إجابات بديلة؛ الملخص والاقتراحات المحلية والمرفقات تعمل، مع حالة «الخدمة غير متاحة على الخادم بعد» |
| التحليل متعدد الجلسات | النتائج المحفوظة، جدول المقارنة، وتقرير المقارنة بلا تحليل |
| درجة الصحة | التقدير المحلي |
| الحدود المقترحة | الحدود العامة |

لا تُعرض إجابة محاكاة في أي مسار. أسئلة المساعد لا تدخل صندوق الإرسال المؤجل؛ سؤال بلا شبكة يفشل ويُعاد يدوياً، ويُفقد بإغلاق التطبيق.

<a id="s15"></a>

## 15. التخزين المحلي ونماذج البيانات

### الجرد الكامل للتخزين المحلي

لا توجد قاعدة بيانات ولا تخزين آمن. التخزين كله `SharedPreferences` بنصوص JSON، مع ثلاثة مجلدات ملفات. لا يوجد تشفير؛ Base64Url في أسماء المفاتيح ترميز فقط.

#### مفاتيح خاصة بكل مركبة

`<b64>` = هوية المركبة بترميز Base64Url، و`<v>` = الهوية كما هي.

| المفتاح | المالك | المحتوى | الحد | عند التلف |
|---|---|---|---|---|
| `trip_log_v1.vehicle.<b64>.trips` | `TripStore` | ملخصات الرحلات | 200 رحلة | تُتخطى التالفة وتُنسخ إلى `.trips.backup` (آخر 20) |
| `trip_log_v1.vehicle.<b64>.in_progress` | `TripStore` | لقطة الرحلة الجارية | واحدة، كل 15 ث | تُنقل إلى `.in_progress.backup` |
| `odometer_sync.v1.ledger.<v>` | `OdometerLedgerStore` | رحلات مطبّقة، تدقيق، مرجع، تعارض، مؤشر، قيمة الخادم | 200 سطر تدقيق؛ 400 رحلة مشمولة، وغير المشمولة بلا حد | نسخة `.corrupt_backup` ويُعاد البناء |
| `maintenance_center.v1.items.<v>` | `MaintenancePlanStore` | بنود الخطة | بلا حد | `.corrupt_backup`، والمختلفة بلاحقة زمنية |
| `maintenance_center.v1.odometer.<v>` | `MaintenancePlanStore` | قراءات العداد | 200 قراءة | كذلك |
| `baseline_v1.vehicle.<b64>.collector` | `BaselineStore` | نافذة الجمع، المعلّقة، آخر مرجع مُرسل | محدود بعدد المجموعات | `.corrupt` (نسخة واحدة) |
| `baseline_v1.vehicle.<b64>.remote` | `BaselineStore` | آخر نتيجة خادم | واحدة | كذلك |
| `vehicle_health_v1.vehicle.<b64>.profile` | `LocalHealthRecordRepository` | ملف المركبة، ومنه VIN | واحد | **يُتجاهل بلا نسخة** |
| `vehicle_health_v1.vehicle.<b64>.scans` | نفسه | جلسات الفحص وردودها الخام | 100 | **قائمة فارغة ثم يُكتب فوقها** |
| `vehicle_health_v1.vehicle.<b64>.dtcs` | نفسه | سجل الأكواد | بلا حد (سجل لكل كود) | كذلك |
| `vehicle_health_v1.vehicle.<b64>.readings` | نفسه | قراءات الحساسات | 4000 لكل الحساسات معاً | كذلك |
| `vehicle_health_v1.vehicle.<b64>.maintenance` | نفسه | سجل الصيانة | 500 | كذلك |
| `vehicle_health_first_scan_v1.<v>` | `AppController` | علم الفحص الأول | `bool` | — |
| `sensor_anomalies_v1.<v>` | `SensorAnomalyTracker` | حلقات الشذوذ | 100، المفتوح لا يُحذف | **يُكتب فوقه بلا نسخة** |
| `vehicle_monitoring_v1.dtc_snapshot.<v>` | `MonitoringSettings` | آخر لقطة أكواد | واحدة | يُتجاهل |
| `live_recordings_v1.<v>` | `AppController` | تسجيلات حية | 20 تسجيلاً × 600 عينة | **يُكتب فوقه بلا نسخة** |
| `multi_analysis_v1.<v>` | `AppController` | نتائج التحليل المتعدد | 10 | **يُكتب فوقه بلا نسخة** |

#### مفاتيح عامة

| المفتاح | المالك | المحتوى | الحد |
|---|---|---|---|
| `pending_submissions_v1.queue` | `PendingSubmissionQueue` | المعلّق والفاشل لكل المركبات | 300 معاً؛ يُقص الأقدم غير الفاشل مع تحذير. نسخة `.corrupt_backup` |
| `vehicle_notifications_v1.items` | `NotificationCenter` | الإشعارات | 300. نسخة `.corrupt_backup` |
| `vehicle_notifications_v1.preferences` / `.dedupe` / `.dismissed_backend_ids` | نفسه | تفعيل الأنواع، منع التكرار، المحذوف | المحذوف 500 |
| `vehicle_monitoring_v1.preferences` / `.server_thresholds` / `.known_vehicles` / `.ai_reference` | `MonitoringSettings` | إعدادات المراقبة والحدود والأسماء | خرائط بالمركبة. نسخة `.corrupt_backup` |
| `vehicle_specs_v1` | `VehicleSpecStore` | مواصفات المركبات | 200 مركبة. التالف يُكتب فوقه |
| `vehicle_images_v1.meta` / `.pending_deletes` | `VehicleImageRepository` | بيانات الصور المخصصة | التالف يوقف الكتابة |
| `inspection_history_v1` | `HistoryRepository` | سجل الفحوص النصي، **غير معزول بالمركبة** | 100. التالف يُكتب فوقه |
| `vehicle_health_v1.profile_index` | `LocalHealthRecordRepository` | فهرس الملفات | — |
| `trip_log_v1.in_progress_index` | `TripStore` | مركبات لها رحلة جارية | — |
| `trip_log_v1.auto_record`، `trip_route_v1.consent` | `TripStore`، `TripRouteTrackingService` | إعدادان قديمان بلا أثر | `bool` |
| `trip_route_v1.street_map` | `StreetTileService` | موافقة خريطة الشوارع | `bool` |
| `selected_vehicle_v1`، `device_vehicle_map_v1` | `AppController` | المركبة النشطة وربط الجهاز بها، ومنها VIN | سجل لكل جهاز |
| `vehicle_protocol_map_v1` | `AppController` | بروتوكول كل مركبة | — |
| `vehicle_make_v1`، `vehicle_model_v1`، `vehicle_year_v1` | `AppController` | الاختيار اليدوي | — |
| `live_favorites_v1` | `AppController` | حساسات مفضلة، لكل المركبات | — |
| `app_theme_mode_v1`، `ui_reduce_motion_v1`، `ui_haptics_v1` | `AppController` | تفضيلات الواجهة | — |
| `app_theme_colors_v1` | `AppController` | ألوان التطبيق: اسم الطقم أو الألوان الخاصة (JSON). التالف يعود إلى الأصلي | — |
| `vehicle_paint_v1` | `AppController` | لون كل سيارة في المجسّم | — |
| `virtual_garage_v1` | `GarageStore` | مظهر كل مركبة في المرآب الافتراضي وبيئتها، وجودة العرض (JSON) | — |
| `acct/<بصمة الحساب>/…` | `AccountStorage` | كل المفاتيح السابقة الخاصة بالمستخدم بعد تسجيل الدخول. بلا حساب تبقى بأسمائها | لكل حساب |
| `acct/<بصمة الحساب>/vehicle_claims_v1` | `VehicleClaimService` | سيارات سُجّلت قبل الحساب وحالة ربطها | لكل حساب |
| `acct/<بصمة الحساب>/fleet_cache_v1` | `FleetController` | آخر قائمة للأسطول، بلا مواقع | أسطول واحد |
| `body_signals_v1` | `BodySignalService` | البتات التي تعلّمها التطبيق لكل مركبة: الأبواب والأضواء (JSON) | — |
| `ble_last_device_v1` | `BleObdService` | آخر جهاز | واحد |
| `user_activity_v1.last_active` / `.welcome_variation` | `UserLastActiveTracker` | آخر نشاط | — |

#### ذاكرات مؤقتة

| الموضع | المحتوى | الحد والصلاحية |
|---|---|---|
| `vin_decode_nhtsa_v1:<VIN>` + `.index` | فك VIN (رقم الهيكل في اسم المفتاح نفسه) | 30 رقماً؛ 180 يوماً، والفشل 7 |
| `vehicle_catalog_nhtsa_models_v1:*` + `.index` | موديلات NHTSA | 40؛ 30 يوماً |
| `vehicle_catalog_recent_v1` | الشركات الأكثر اختياراً | 30 |
| `vehicle_image_lookup_v1:*` + `.index` | نتيجة البحث عن صورة | 60؛ 30 يوماً، والفشل 3 |
| `vehicle_logo_v1:<slug>`، `vehicle_logo_miss_v1:<slug>`، `vehicle_logo_index_v1` | شعارات PNG بترميز Base64 | 48 شعاراً، حتى 256 كيلوبايت للواحد؛ الفشل 7 أيام |
| `<Temporary>/street_tiles/*.img` و`*.json` | مربعات الخريطة وETag | 1500 صورة؛ مدة الخادم أو 7 أيام |

#### ملفات

| المجلد | المالك | الكتابة |
|---|---|---|
| `<ApplicationSupport>/trip_routes/<b64>/<tripId>.jsonl` | `FileTripRouteStorage` | إلحاق مع `flush` |
| `<ApplicationSupport>/vehicle_images/*.jpg` | `AppSupportImageFileStore` | ملف مؤقت ثم إعادة تسمية |
| `<Library>/Sounds/*.wav` (iOS) | `SystemNotifier` | نسخ أصوات التنبيه مرة واحدة |

### نماذج البيانات والعلاقات

العلاقات منطقية بالمعرّف داخل JSON؛ لا يفرضها مخزن البيانات.

```mermaid
erDiagram
    VehicleHealthProfile ||--o{ DiagnosticScanSession : "vehicleId"
    VehicleHealthProfile ||--o{ DtcRecord : "مفتاح المركبة"
    VehicleHealthProfile ||--o{ SensorReading : "vehicleId"
    VehicleHealthProfile ||--o{ MaintenanceRecord : "vehicleId"
    VehicleHealthProfile ||--o{ TripSummary : "vehicleId"
    VehicleHealthProfile ||--o{ MaintenancePlanItem : "vehicleId"
    VehicleHealthProfile ||--o{ OdometerReading : "مفتاح المركبة"
    VehicleHealthProfile ||--|| OdometerLedger : "مفتاح المركبة"
    VehicleHealthProfile ||--o| BaselineCollector : "vehicleId"
    DiagnosticScanSession ||--o{ DiagnosticRawRecord : "rawRecords"
    MaintenanceRecord ||--o| RepairVerification : "verification"
    MaintenanceRecord }o--o| DiagnosticScanSession : "scanIdBefore"
    TripSummary ||--o| TripRouteInfo : "route"
    TripSummary ||--o{ TripLocationPoint : "ملف tripId"
    OdometerLedger ||--o{ AppliedTrip : "trips"
    OdometerLedger ||--o{ OdometerUpdateRecord : "history"
    OdometerLedger ||--o| OdometerConflict : "conflict"
    OdometerLedger ||--o| ServerOdometer : "server"
    AppliedTrip |o--o| TripSummary : "id"
    BaselineCollector ||--o{ SensorConditionStats : "aggregates"
    PendingSubmission }o--|| VehicleHealthProfile : "vehicleId"
    TripSummary {
        string id PK
        string vehicleId FK
        datetime startedAt
        datetime endedAt
        double distanceKm
        string completeness
    }
    AppliedTrip {
        string id PK
        double km
        double countedKm
        bool partial
        bool removed
        bool fromBackend
    }
    OdometerReading {
        double km
        string source
        datetime recordedAt
        string note
    }
    MaintenancePlanItem {
        string id PK
        string category
        double intervalKm
        int intervalMonths
        double lastServiceKm
    }
    DtcRecord {
        string code PK
        string status
        int occurrenceCount
        bool activeInLatestScan
    }
    SensorConditionStats {
        string sensorKey
        string condition
        string ambient
        int count
        double mean
        double m2
    }
    PendingSubmission {
        string id PK
        string kind
        int attempts
        datetime nextAttemptAt
    }
```

`VehicleHealthProfile` هنا ملف محلي؛ سجل المركبة الرسمي لدى الخادم، ونسخته المحلية `VehicleDetailsRecord` في `selected_vehicle_v1`.

### مخاطر فقدان البيانات

**حجم `SharedPreferences` ونمط الكتابة.** على Android تستخدم النسخة المستخدمة `commit()` على ملف XML واحد، فكل كتابة تعيد كتابة الملف بكل مفاتيحه. تقديرات محسوبة من شكل الحقول، لا مقاسة:

| المفتاح | الحجم التقريبي عند الحد | معدل الكتابة أثناء القيادة |
|---|---|---|
| `readings` | نحو 1.2 ميجابايت (4000 × 305 بايت) | كل 16 قراءة أو 60 ثانية؛ مع فيرموير v2 نحو 2–4 مرات في الدقيقة |
| `live_recordings_v1` | نحو 3 ميجابايت لعشرة حساسات | عند إيقاف التسجيل |
| `in_progress` | بضعة كيلوبايت | كل 15 ثانية |
| `baseline ... collector` | مئات الكيلوبايت كحد أعلى | كل 30 لقطة أو 60 ثانية |

**نوافذ الانهيار:**

| اللحظة | الأثر |
|---|---|
| أثناء رحلة | فقد حتى 15 ثانية من الملخص، وحتى 10 نقاط أو 30 ثانية من المسار |
| بين `saveTrip` و`clearInProgress` | تُستعاد اللقطة الأقدم وتحل محل الملخص النهائي بالمعرّف نفسه بسبب `appClosed`؛ لا تكرار |
| بعد حفظ الرحلة وقبل العداد | `catchUp` يكمل |
| بعد حذف الرحلة وقبل العلامة والصندوق | قد لا يصل طلب الحذف إلى الخادم |
| قراءات الصحة | فقد ما في الذاكرة: حتى 15 قراءة أو 60 ثانية |

**أخرى:** `TripStore` و`MaintenancePlanStore` و`BaselineStore` و`LocalHealthRecordRepository` لا تفحص القيمة `false` التي قد يعيدها `setString`؛ `OdometerLedgerStore` وحده يفحصها.

<a id="s16"></a>

## 16. مزامنة البيانات

### صندوق الإرسال المؤجل

`PendingSubmissionQueue` في `lib/data/pending_submission_queue.dart`، ونسخته الوحيدة `AppController.outbox` (`lib/controllers/app_controller.dart:308`). الواجهة: `lib/screens/sync_status_screen.dart`.

| البند | القيمة |
|---|---|
| مفتاح التخزين | `pending_submissions_v1.queue` في SharedPreferences، JSON بصيغة `{v: 1, pending, failed}` |
| نسخة احتياطية عند التلف | `pending_submissions_v1.queue.corrupt_backup` |
| الحد الأقصى | 300 عنصر (المعلّقة والفاشلة معاً) |
| الترتيب | FIFO حسب `createdAt` |
| التأجيل المؤقت | 30 ث × 2^(المحاولات−1)، بسقف 6 ساعات |
| نقطة غير منشورة | 24 ساعة |
| عدد المحاولات | بلا سقف؛ لا يُحذف عنصر بسبب كثرة الفشل |
| متى يُفرَّغ | عند بدء التطبيق، كل 5 دقائق (`:952`)، بعد كل إضافة، عند العودة للواجهة، وبزر شاشة المزامنة |

كل عنصر يحمل `id` و`kind` و`vehicleId` و`payload` و`createdAt` و`attempts` و`lastError` و`lastErrorKind` و`nextAttemptAt` و`failedAt`.

| `kind` | المعرّف | من يضيفه | قاعدة الاستبدال |
|---|---|---|---|
| `trip` | `trip_id` | انتهاء رحلة كافية البيانات (`lib/controllers/app_controller.dart:4367`) | لكل رحلة عنصر |
| `tripDelete` | `trip-delete:<id>` | حذف المستخدم رحلة (`:4384`)، بعد إلغاء إرسالها إن كان معلّقاً | لكل رحلة عنصر |
| `odometer` | `odo-<hash>` للقراءة، و`odometer-estimate:<v>` للتقدير | قراءة ECU أو يدوية، أو تقدير الرحلات | التقدير: الأحدث يستبدل |
| `maintenancePlan` | `maintenancePlan:<v>` | بعد 5 ث من تغيّر الخطة أو العداد (`:4334`) | الأحدث يستبدل |
| `capabilities` | `capabilities:<v>` | بعد فحص شامل لم يفشل (`:4223`) | الأحدث يستبدل |
| `liveRecording` | `rec-<µs>` | إيقاف تسجيل حي (`:5767`) | لكل تسجيل عنصر |
| `scan` | `scan:<scanId>` | تغيّر الأعطال في المراقبة، أو فشل الحفظ بزر بخطأ شبكة أو 5xx | لكل جلسة عنصر |
| `vehicleSpecs` | `vehicle-specs:<id>` | تسجيل أو تعديل المواصفات (`:586`) | الأحدث يستبدل |
| `vehicleImage` | `vehicle-image:<v>` | رفع صورة أو حذفها | الأحدث يستبدل؛ الطلب المتقادم يُنهى بلا أثر |
| `notification` | `notification:<id>` | كل تنبيه محلي لمركبة مسجّلة | لكل تنبيه عنصر |
| `notificationState` | `notification-state:<v>:<µs>` | كل قراءة أو إقرار أو حل | **لا استبدال**: عنصر جديد كل مرة |
| `notificationPreferences` | `notification-preferences:<v>` | بعد 3 ث من تغيّر التفضيلات | الأحدث يستبدل |
| `alertThresholds` | `alert-thresholds:<v>` | حفظ الحدود | الأحدث يستبدل |
| `sensorAnomaly` | `sensor-anomaly:<id>` | بداية الحلقة وتصاعدها وتعافيها، ومرة كل 60 ث كحد أقصى وهي مفتوحة | الأحدث يستبدل |
| `baseline` | — | لا أحد: فرع الإرسال موجود (`:4905`) بلا مُضيف، والدفعة تُرسل مباشرة من الشاشة | — |

قواعد مهمة:

- استبدال عنصر معلّق يبقي موضعه وموعد تأجيله؛ واستبدال عنصر فاشل يعيده إلى الانتظار بعدّاد مصفّر.
- إن استُبدلت الحمولة أثناء الإرسال يبقى العنصر الجديد ويُرسل لاحقاً.
- `409 TRIP_DELETED` ليس فشلاً: تُحذف الرحلة ومسارها محلياً ويُزال العنصر (`:4863`).
- الفاشلة لا تُعاد تلقائياً. للمستخدم «إعادة» (`retryFailed`) أو «حذف» بتأكيد (`discard`).
- عند تجاوز 300 يُحذف الأقدم من المعلّقة أياً كان نوعه، ويظهر `warning` في شاشة المزامنة.

```mermaid
stateDiagram-v2
    state "بانتظار الإرسال" as Pending
    state "قيد الإرسال" as Sending
    state "مؤجل (30 ث حتى 6 س)" as Backoff
    state "مؤجل 24 ساعة" as Deferred
    state "فاشل ينتظر المستخدم" as Failed
    [*] --> Pending: enqueue
    Pending --> Sending: flush وحان الموعد
    Sending --> [*]: نجاح أو TRIP_DELETED
    Sending --> Pending: استُبدلت الحمولة أثناء الإرسال
    Sending --> Backoff: شبكة، مهلة، 5xx، 429، 401، 403
    Sending --> Deferred: 404، 405، 501 بلا رمز مورد
    Sending --> Failed: 4xx أو مورد غير موجود
    Backoff --> Sending: انقضى التأجيل
    Deferred --> Sending: بعد 24 ساعة
    Failed --> Pending: retryFailed أو حمولة جديدة
    Failed --> [*]: discard
    Pending --> [*]: discard أو تجاوز 300
```

### تدفق المزامنة

عند اختيار مركبة أو استعادتها، `_onActiveVehicleChanged` (`lib/controllers/app_controller.dart:3790`) و`_onMonitoredVehicleChanged` (`lib/controllers/app_controller_monitoring.dart:481`) يطلقان طلبات القراءة معاً: الخطة والرحلات والعداد، والتنبيهات، والدرجة وسجلها، والشذوذ، والصورة، والحدود.

| البيانات | الإرسال | الجلب | حل التعارض |
|---|---|---|---|
| **الرحلات** | عبر الصندوق عند الانتهاء؛ «غير الكافية» لا تُرسل | `since` = المؤشر المحفوظ (أو 1970)، صفحات 200، حتى 50 صفحة، الأقدم أولاً | المؤشر أكبر `received_at` من الخادم لا ساعة الهاتف؛ حذف جهاز آخر يحذف محلياً بلا رسالة؛ خادم بلا `received_at` يُقرأ منه صفحة واحدة بلا حذف. الرحلات المجلوبة تدخل حساب العداد ولا تضاف إلى سجل الرحلات المعروض |
| **العداد** | القراءة المؤكدة، والتقدير بعنصر واحد يُستبدل | `maintenance-plan` ثم `trips` ثم `odometer`، كل 15 دقيقة كحد أدنى؛ ويُعاد جلب `odometer` بعد كل دورة أرسلت رحلة أو عداداً | قيمة الخادم تحل محل المحلية إن تطابقت القراءة المرجعية، وتضاف إليها رحلات لم يعتمدها |
| **التنبيهات** | كل تنبيه محلي، ثم حالاته | عند الاختيار وبعد الفحص الشامل | إزالة التكرار بالمعرّف؛ الموجود لا يُحدَّث؛ المحذوف لا يعود |
| **الشذوذ** | حلقة واحدة تُحدَّث | مرة لكل مركبة في الجلسة، 100 حلقة | حلقات أجهزة أخرى المفتوحة تُعد متعافية على هذا الهاتف |
| **خطة الصيانة** | PUT كامل | سجل العداد فقط | لا اندماج للبنود: آخر كتابة تفوز |
| **سجل الصيانة والملف وقراءات الحساسات** | **لا تُرسل** | شاشة السجل تقرأها | — |
| **خط الأساس** | بزر فقط، مباشرة؛ عند الفشل تبقى النافذة محلياً | بزر التحديث؛ النسخة الأخيرة تُخزَّن | رد مركبة أخرى يُرفض |
| **جلسات الفحص** | تلقائياً حين يكتشف الفحص الدوري تغيّراً، وبزر في غير ذلك | شاشة السجل البعيد | فحص وجود ثم POST في مسار الزر؛ POST مباشر في الصندوق |

الفحص الشامل اليدوي **لا يُرفع تلقائياً**: يُرفع بزر الحفظ (`lib/screens/diagnostic_scanner_screen.dart:1853`، `lib/screens/health_screen.dart:292`).

```mermaid
sequenceDiagram
    autonumber
    participant U as "الشاشة"
    participant C as "AppController"
    participant Q as "PendingSubmissionQueue"
    participant A as "HealthBackendApi"
    participant S as "الخادم"
    U->>C: اختيار مركبة
    par قراءات متوازية
        C->>A: getMaintenancePlan ثم listTrips ثم getOdometer
        A->>S: GET maintenance-plan و trips?since و odometer
        S-->>C: سجل العداد والتغييرات والقيمة
    and
        C->>A: getNotifications و getHealthScore
        A->>S: GET notifications و health-score
        S-->>C: التنبيهات والدرجة
    end
    C->>Q: enqueue عند انتهاء رحلة
    Q->>Q: حفظ في SharedPreferences
    C->>Q: flush
    Q->>A: submitTrip
    A->>S: POST trips مع Idempotency-Key
    alt نجاح
        S-->>A: status true
        A-->>Q: إزالة العنصر
        C->>A: getOdometer
        A->>S: GET odometer
    else خطأ 5xx أو شبكة
        A->>A: إعادة بعد 1 ث ثم 2 ث
        A-->>Q: تأجيل أُسّي
    else 404 بلا رمز
        A-->>Q: تأجيل 24 ساعة
    else 4xx
        A-->>Q: نقل إلى الفاشلة
    end
```

### منع التكرار

| البيان | المفتاح | الآلية |
|---|---|---|
| الرحلة محلياً | `trip-<زمن>-<عشوائي>` | `saveTrip` يستبدل بالمعرّف |
| الرحلة على الخادم | `Idempotency-Key = trip_id` | استبدال الحمولة في الصندوق بالمعرّف نفسه |
| مسافة الرحلة في العداد | معرّف الرحلة في السجل | حساب لا تراكم؛ علامة `removed` تمنع عودتها |
| القيادة نفسها من هاتفين | تداخل زمني | أطول مسافة فقط |
| قراءة العداد | `odo-<fnv1a(مركبة، وقت، كم، مصدر)>` | معرّف الصندوق ومفتاح التكرار معاً |
| العداد المحسوب | `odometer-estimate:<v>` | عنصر واحد لكل مركبة، الأحدث يفوز |
| قراءة ECU الحية | — | تُرسل كل 1 كم أو 10 دقائق |
| خطة الصيانة | `maintenancePlan:<v>` | الأحدث يفوز |
| دفعة خط الأساس | `<v>@<بداية النافذة>` | معرّف ثابت حتى ينجح الإرسال |
| جلسة الفحص، سجل الصيانة | `id` | استبدال بالمعرّف |

### الصندوق المؤجل والعمل دون اتصال

كل ما سبق يعمل محلياً بلا إنترنت. `PendingSubmissionQueue` يرسل بترتيب الإضافة عند الإقلاع، وبعد كل إضافة، وكل 5 دقائق، وعند العودة للتطبيق.

| النتيجة | السلوك |
|---|---|
| نجاح | يُحذف العنصر، إلا إن استُبدلت حمولته أثناء الإرسال |
| شبكة أو مهلة | تأجيل أُسّي من 30 ثانية إلى 6 ساعات، وتتوقف الدورة |
| `5xx`، `401/403`، رد غير صالح | تأجيل أُسّي |
| مسار غير منشور (404/405/501) | تأجيل 24 ساعة |
| رفض بيانات، أو `NOT_FOUND` و`VEHICLE_NOT_FOUND` | قائمة الفاشل بانتظار المستخدم |

استبدال حمولة عنصر مؤجل لا يلغي تأجيله، فقد ينتظر العداد المحدّث حتى 24 ساعة.

ما **لا** يُستعاد من الخادم بعد إعادة التثبيت: قائمة الرحلات (تدخل العداد فقط)، المسارات، بنود خطة الصيانة، نافذة خط الأساس، وسجل الصحة المحلي الذي لم يُرسل يدوياً.

<a id="s17"></a>

## 17. مسارات عمل النظام والمخططات

يربط هذا القسم كل مسار عمل بشرحه التفصيلي ومخططه، ثم يعرض الدورة الكاملة للبيانات.

| مسار العمل | الشرح والمخطط |
|---|---|
| الاتصال بالجهاز وإعادة الاتصال | [القسم 12](#s12): دورة حياة الاتصال (مخطط حالات) |
| كشف بروتوكول المركبة | [القسم 12](#s12) من جهة التطبيق، و[القسم 13](#s13) للمحرك نفسه (مخطط) |
| التواصل مع ECU وطابور الأوامر | [القسم 12](#s12): طابور الأوامر (مخطط تسلسل) |
| جمع البيانات الحية ومعالجتها | [القسم 7](#s7): خط المراقبة الحية (مخطط)، و[القسم 12](#s12): القراءة الحية |
| الفحص التلقائي للأعطال | [القسم 7](#s7): الفحص التلقائي |
| الفحص الشامل | [القسم 12](#s12): الفحص الشامل (مخطط) |
| تحليل الأعطال بالذكاء الاصطناعي | [القسم 14](#s14): تحليل أكواد الأعطال (مخطط) |
| توليد الإشعارات | [القسم 7](#s7): مركز الإشعارات (مخطط) |
| صحة المركبة وخط الأساس | [القسم 7](#s7): خط الأساس ومحرك الصحة |
| الصيانة | [القسم 7](#s7): مركز الصيانة |
| الرحلات والمسار | [القسم 7](#s7): الرحلات (مخطط حالات) ومسار الرحلة |
| مزامنة العداد | [القسم 7](#s7): العداد ومزامنته (مخطط) |
| التخزين المحلي | [القسم 15](#s15): الجرد الكامل ومخطط الكيانات |
| المزامنة مع الخادم | [القسم 16](#s16): صندوق الإرسال (مخطط حالات) |
| التواصل مع الخادم | [القسم 11](#s11) (مخطط تسلسل) |
| محادثات المساعد | [القسم 14](#s14): تسلسل طلب المساعد (مخطط) |
| التنقل بين الشاشات | [القسم 8](#s8): خريطة التنقل (مخطط) |

### الدورة الكاملة للقطة حية واحدة

```mermaid
flowchart TB
  T["VehicleMonitor: دورة كل 2 إلى 10 ثوانٍ"] --> R["DiagnosticScanService.readLiveValues ثم BATT"]
  R --> I["AppController._ingestLiveValues"]
  I --> UI["لوحة البيانات الحية والمقاييس"]
  I --> H["قراءات الصحة: قراءة كل 30 ث لكل حساس"]
  H --> HS[("سجل الصحة: آخر 4000 قراءة")]
  HS --> HE["HealthAnalysisEngine: الدرجة والاتجاهات"]
  I --> S["LiveSample"]
  S --> TR["TripRecorder"]
  S --> BL["BaselineCollector"]
  S --> AL["LiveAlertEvaluator"]
  S --> OD["عداد ECU إن وُجد PID A6"]
  BL --> DR["detectBaselineDrift كل 5 دقائق"]
  AL --> AN["SensorAnomalyTracker"]
  DR --> AN
  AN --> NC["NotificationCenter"]
  NC --> AD["AlertDispatcher: لافتة وإشعار نظام"]
  TR --> OS["OdometerSynchronizationService"]
  OD --> OS
  OS --> MC["مركز الصيانة: الاستحقاقات"]
  TR --> OB["PendingSubmissionQueue"]
  AN --> OB
  NC --> OB
  OS --> OB
  BL --> API["HealthBackendApi"]
  OB --> API
  API --> SV["خادم المشروع"]
```

نقطة يجب الانتباه لها عند أي تعديل: `LiveSample` يحمل **قيم الدورة الحالية فقط**، لا آخر القيم المعروفة. كل مستهلك يعد القراءات المتتالية يتأثر بذلك، وهو أصل المشكلة `CORE-1`.

<a id="s18"></a>

## 18. حالة تنفيذ الميزات

كل اختبار مذكور هنا شُغّل ضمن `flutter test` أو `firmware_tests/run_tests.sh` ونجح ([القسم 23](#s23)). «مكتملة ومؤكدة باختبارات آلية» لا تعني أنها جُرّبت على سيارة أو خادم حقيقي.

### نواة التطبيق والمراقبة

| الميزة | الحالة | الملفات | الاعتماديات | مشاكل معروفة | مستوى التحقق |
|---|---|---|---|---|---|
| الإقلاع وإدارة الحالة | منفذة دون اختبار | `main.dart`، `app_scope.dart` | كل الخدمات | `CORE-4`، `CORE-12`، `CORE-19` | قراءة الكود |
| حفظ المظهر | مكتملة ومؤكدة باختبارات آلية | `app_controller.dart:667` | `SharedPreferences` | لا | `test/app_controller_test.dart` |
| تخصيص ألوان التطبيق | مكتملة ومؤكدة باختبارات آلية | `lib/screens/appearance_screen.dart` | `SharedPreferences` | لا | `test/theme_customization_test.dart` |
| عرض السيارة ثلاثي الأبعاد حسب نوع الهيكل | مكتملة ومؤكدة باختبارات آلية | `lib/widgets/vehicle_3d/` | `SharedPreferences` | لا | `test/vehicle_3d_test.dart` |
| المرآب الافتراضي ثلاثي الأبعاد | مكتمل بنماذج مضمّنة؛ مكتبة الخادم غير موجودة بعد. لم يُختبر على أندرويد ولا هاتف حقيقي | `lib/screens/virtual_garage_screen.dart` | `GarageStore` | لا (معطّل) | `test/garage_logic_test.dart`، `test/virtual_garage_screen_test.dart`. التفاصيل: `3D_VIRTUAL_GARAGE_IMPLEMENTATION_REPORT.md` |
| حركة المجسّم مع حركة السيارة | مكتملة ببيانات معزولة؛ لم تُختبر مع سيارة حقيقية | `lib/services/vehicle_motion_tracker.dart` | `GarageStore` | لا | `test/vehicle_motion_tracker_test.dart`. التفاصيل: `REALTIME_3D_VEHICLE_MOTION_IMPLEMENTATION_REPORT.md` |
| تبويب «وضع القيادة» والسيارات الحديثة والأماكن الواقعية | مكتملة؛ لم تُختبر على هاتف | `tool/virtual_garage/importer` | `assets/virtual_garage` | لا | `test/garage_logic_test.dart`. المصادر والتراخيص: `assets/virtual_garage/ATTRIBUTION.md` |
| أبواب السيارة الحقيقية وأضواؤها في وضع القيادة | مكتملة بالمحاكاة، والفيرموير 5.3.0 مثبّت؛ تحتاج سيارة CAN ولم تُختبر على سيارة | `lib/services/body_signal_service.dart`، `lib/screens/body_signals_screen.dart` | أوامر `MON` (فيرموير 5.3.0) | لا | `test/body_signals_test.dart`، `test/body_signals_screen_test.dart` |
| الفحص التلقائي كل 60 ث | تحتاج اختباراً على جهاز حقيقي | `vehicle_monitor.dart`، `dtc_change_detector.dart` | BLE | `CORE-2`، `CORE-15` | `test/vehicle_monitor_test.dart`، `test/app_controller_monitoring_test.dart` |
| الجمع الحي التلقائي | فيها مشاكل محتملة | `app_controller.dart:3412, 5405` | BLE، `PidCatalog` | `CORE-3`، `CORE-4`، `CORE-7` | `test/automatic_live_data_test.dart` |
| تنبيهات الحرارة والدوران والزيت | تحتاج اختباراً على جهاز حقيقي | `local_alert_rules.dart` | الجمع الحي | لا | `test/smart_alerts_test.dart`، `test/automatic_live_data_test.dart` (التبريد) |
| تنبيهات الجهد والوقود والخليط وMAF | فيها مشاكل محتملة | `local_alert_rules.dart` | الجمع الحي | `CORE-1` | القاعدة مختبرة منفردة، ولا اختبار لها عبر نمط القراءة الفعلي في v2 |
| سجل شذوذ الحساسات | فيها مشاكل محتملة | `sensor_anomaly_tracker.dart` | المقيّم | `CORE-13`، `CORE-14` | `test/sensor_anomaly_test.dart` |
| انحراف خط الأساس | تحتاج خادماً | `local_alert_rules.dart:1974` | إرسال خط الأساس | `CORE-16` | `test/sensor_anomaly_test.dart` (الدالة منفردة) |
| مركز الإشعارات | مكتملة ومؤكدة باختبارات آلية | `notification_center.dart` | `SharedPreferences` | `CORE-15`، `CORE-17` | `test/notification_center_test.dart` |
| مزامنة الإشعارات مع الخادم | تحتاج خادماً | `app_controller.dart:4953` | `HealthBackendApi` | `CORE-9`، `CORE-17` | قراءة الكود |
| التسليم والتذكير | مكتملة ومؤكدة باختبارات آلية | `alert_dispatcher.dart` | المركز، `SystemNotifier` | `CORE-18`، `CORE-21` | `test/alert_dispatcher_test.dart` |
| إشعارات النظام والأصوات | تحتاج اختباراً على جهاز حقيقي | `system_notifier.dart` | `flutter_local_notifications` | `CORE-21` | قراءة الكود؛ الاختبارات تستخدم بديلاً وهمياً |
| اللافتة الحرجة والشريط | منفذة دون اختبار | `main.dart:159-255` | المركز | `CORE-10` | لم أجد اختباراً للافتة العامة |
| الخدمة الأمامية على Android | تحتاج اختباراً على جهاز حقيقي | `background_monitor_host.dart` | `flutter_foreground_task` | `CORE-11` | `test/app_controller_monitoring_test.dart` ببديل وهمي |
| المراقبة في الخلفية على iOS | غير منفذة | `background_monitor_host.dart:80` | قيود النظام | لا | معلنة صراحة في الواجهة |
| تبديل المركبة والعزل | فيها مشاكل محتملة | `app_controller.dart:447, 3790` | كل المخازن | 2، 5، 6، 8، 10، 20، 26-28 | `test/app_controller_test.dart`، `test/automatic_live_data_test.dart` |
| تسجيل البيانات الحية | فيها مشاكل محتملة | `app_controller.dart:5689` | الجمع الحي، الصندوق | `CORE-6` | لا اختبار |
| رسالة العودة | مكتملة ومؤكدة باختبارات آلية | `user_last_active_tracker.dart`، `welcome_back_message_service.dart` | الصيانة، العداد | لا | `test/smart_welcome_back_test.dart` |
| الواجهة الإنجليزية وLTR | منفذة جزئياً | `main.dart:64, 79` | لا | `CORE-22` | لا إعداد لتغيير اللغة |
| إعداد نشر Android وiOS | منفذة جزئياً | `android/app/build.gradle.kts` | لا | `CORE-23` | قراءة الكود |

### الاتصال والتشخيص

| الميزة | الحالة | الملفات | الاعتماديات | مشاكل معروفة | مستوى التحقق |
|---|---|---|---|---|---|
| البحث والأذونات | منفذة دون اختبار | `ble_obd_service.dart` | `permission_handler` | — | قراءة كود |
| الاتصال والمصافحة | مكتملة ومؤكدة باختبارات آلية | `ble_obd_service.dart` | `flutter_blue_plus` | `OBD-18` | `test/ble_auto_reconnect_test.dart` (منصة وهمية) |
| إعادة الاتصال التلقائي | مكتملة ومؤكدة باختبارات آلية، وتحتاج اختباراً على جهاز حقيقي | `ble_obd_service.dart`، `app_controller_monitoring.dart` | خدمة أمامية على Android | `OBD-13` | `test/ble_auto_reconnect_test.dart` |
| الطابور والوسوم والمهل | فيها مشاكل محتملة | `ble_obd_service.dart` | — | `OBD-4`، `OBD-18` | لا اختبار مباشر لمنطق الطابور أو إهمال الوسوم |
| تصنيف الردود والأوامر | مكتملة ومؤكدة باختبارات آلية | `obd_protocol.dart` | — | — | `test/ble_protocol_v2_test.dart`، `test/ble_command_whitelist_test.dart` |
| كشف البروتوكول وأدواته | مكتملة ومؤكدة باختبارات آلية، وتحتاج اختباراً على جهاز حقيقي | `protocol_detection.dart`، `app_controller.dart` | فيرموير 5.2.0+ | `OBD-16` | `test/protocol_detection_test.dart`، `test/vehicle_connection_tools_test.dart` |
| ذاكرة بروتوكول المركبة | مكتملة ومؤكدة باختبارات آلية | `app_controller.dart` | `PHINT=` | — | `test/vehicle_connection_tools_test.dart` |
| كتالوج PIDs | مكتملة ومؤكدة باختبارات آلية (لبعض القراءات فقط) | `obd_pid_catalog.dart` | — | `OBD-6` | `test/obd_protocol_test.dart`، `test/diagnostic_scan_service_test.dart` |
| القراءة الحية | فيها مشاكل محتملة | `app_controller.dart`، `vehicle_monitor.dart` | مركبة مسجّلة | `OBD-2`، `OBD-5`، `OBD-10`، `OBD-15` | `test/automatic_live_data_test.dart`، `test/vehicle_monitor_test.dart` |
| الفحص الشامل | فيها مشاكل محتملة | `diagnostic_scan_service.dart` | فيرموير v2 | `OBD-1`، `OBD-6`، `OBD-19` | `test/diagnostic_scan_service_test.dart`؛ الإلغاء بلا اختبار |
| الفحص الدوري للأكواد | فيها مشاكل محتملة | `vehicle_monitor.dart`، `dtc_change_detector.dart` | `autoDtcScan` | `OBD-3`، `OBD-12` | `test/vehicle_monitor_test.dart`، `test/app_controller_monitoring_test.dart` |
| إطار التجميد | مكتملة ومؤكدة باختبارات آلية على v2 | `diagnostic_scan_service.dart` | فيرموير v2 | 14 على v1 | `test/diagnostic_scan_service_test.dart` |
| Mode 06 | منفذة جزئياً | `obd_frames.dart` | CAN | بلا تحويل وحدات | `test/diagnostic_scan_service_test.dart` |
| UDS المحسّن | منفذة جزئياً، وتحتاج اختباراً على جهاز حقيقي | `diagnostic_scan_service.dart` | CAN 11-bit | `OBD-7` | فك الردود فقط مغطى |
| مسح الأكواد | فيها مشاكل محتملة | `app_controller.dart` | `DTCCLR` | `OBD-8`، `OBD-11` | منع المسح أثناء الحركة مغطى في `test/app_controller_v2_test.dart` |
| موقع GNSS | مكتملة ومؤكدة باختبارات آلية، وتحتاج اختباراً على جهاز حقيقي | `freematics_gnss_service.dart` | رحلة جارية | — | `test/trip_route_telemetry_test.dart` |
| المنفذ اليدوي | منفذة جزئياً | `app_controller.dart`، `settings_screen.dart` | — | `OBD-8`، `OBD-9` | قراءة كود |
| Mode 05، وCAL-ID وCVN | غير منفذة | — | يسمح بها الفيرموير | — | قراءة كود |
| ABS وSRS وغيرها | غير منفذة، وتحتاج تعديل فيرموير وبيانات صانع | — | — | — | قراءة كود |

أعضاء بلا استخدام داخل `lib/`: `ObdParser.toRawObdResponse` (تستخدمها الاختبارات فقط)، `AppController.readBattery`، `BleObdService.rawResponses`، `isReconnecting`، `responseCharacteristic`، `FirmwareInfo.supportsObdMode`، وبعض ثوابت `ObdCommands`. توجد أيضاً نسختان معلقتان قديمتان من `parseVin` و`parsePlainVin` في `obd_protocol.dart`.

### الفيرموير

| الميزة | الحالة | الملفات | الاعتماديات | مشاكل معروفة | مستوى التحقق |
|---|---|---|---|---|---|
| منطق كشف البروتوكول والجدولة | مكتملة ومؤكدة باختبارات آلية | `obd_detect.h`، `FreematicsOBD.cpp`، `telelogger.ino` | المعالج المساعد | تقاطع مع مؤقت السكون | `firmware_tests/obd_tests.cpp` و`engine_tests.cpp` (محاكاة) |
| اتصال فعلي ببروتوكولات CAN وK-Line | تحتاج اختباراً على جهاز حقيقي | نفسها | مركبة | Golf Mk4 لم يتصل | سجل ميداني موثق دون نجاح |
| KW1281 | منفذة جزئياً | `obd_detect.h` | دعم المعالج المساعد | `ATSP 10` مرفوض | سجل ميداني موثق |
| أوامر BLE v1/v2 والوسوم والتقسيم | منفذة دون اختبار | `telelogger.ino`، `ble_spp_server.c` | BLE | 1، 6، 9 أدناه | قراءة الكود، واختبارات التطبيق بجهاز محاكى |
| التمرير 01–0A | تحتاج اختباراً على جهاز حقيقي | `telelogger.ino` | ECU | `FW-5`، `FW-6` | قراءة الكود |
| UDS للقراءة | تحتاج اختباراً على جهاز حقيقي | `telelogger.ino` | CAN 11-bit | — | قراءة الكود |
| DTC القديم (`03`، `DTCS?`) | فيها مشاكل محتملة | `FreematicsOBD.cpp`، `telelogger.ino` | ECU | `FW-4`، `FW-7` | قراءة الكود |
| مسح DTC | فيها مشاكل محتملة | `telelogger.ino`، `FreematicsOBD.cpp` | ECU | `FW-3` | قراءة الكود |
| VIN المخزّن | منفذة جزئياً | `FreematicsOBD.cpp` | ECU | `FW-8` | قراءة الكود |
| السكون والإيقاظ | فيها مشاكل محتملة | `telelogger.ino`، `config.h` | MEMS | `FW-2`، `FW-10` | قراءة الكود |
| GNSS | تحتاج اختباراً على جهاز حقيقي | `FreematicsPlus.cpp` | مستقبل | `FW-11`، `FW-12` | قراءة الكود |
| MEMS | منفذة دون اختبار | `FreematicsMEMS.cpp` | حساس | — | قراءة الكود |
| تسجيل SD | منفذة دون اختبار | `telestore.cpp` | بطاقة SD | `FW-13` | قراءة الكود |
| رفع القياسات UDP | منفذة دون اختبار | `teleclient.cpp` | شبكة وخادم المصنّع | `FW-20` | قراءة الكود |
| رفع HTTPS | فيها مشاكل محتملة | `teleclient.cpp` | تغيير الإعداد | `FW-15` | قراءة الكود |
| خادم HTTP المحلي | منفذة دون اختبار (معطّل) | `dataserver.cpp` | `ENABLE_HTTPD` | بلا مصادقة | قراءة الكود |
| أمان BLE، ‏OTA، تنزيل ملفات SD | غير منفذة | — | تعديل فيرموير | — | — |

### الرحلات والصيانة والصحة والتخزين

| الميزة | الحالة | الملفات | الاعتماديات | مشاكل معروفة | مستوى التحقق |
|---|---|---|---|---|---|
| تسجيل الرحلات التلقائي | مكتملة ومؤكدة باختبارات آلية؛ تحتاج اختباراً على جهاز حقيقي | `trip_log_controller.dart`، `trip_recorder.dart` | القراءة الحية | `DATA-4` | `trip_recorder_test.dart`، `trip_store_test.dart` |
| استعادة الرحلة المقطوعة | مكتملة ومؤكدة باختبارات آلية | `trip_log_controller.dart` | `TripStore` | `DATA-10` | `trip_store_test.dart`، `odometer_sync_integration_test.dart` |
| مسار الرحلة | مكتملة ومؤكدة باختبارات آلية؛ تحتاج اختباراً على جهاز حقيقي | `trip_route_tracking_service.dart`، `trip_route_storage.dart` | GNSS الجهاز | `DATA-3` | `trip_route_telemetry_test.dart` |
| استهلاك الوقود | مكتملة ومؤكدة باختبارات آلية | `trip_fuel_consumption_calculator.dart` | PID `5E` أو MAF | — | `trip_route_telemetry_test.dart` |
| حساب العداد من الرحلات | مكتملة ومؤكدة باختبارات آلية | `odometer_synchronization_service.dart` | الرحلات، الصيانة | `DATA-8` | `odometer_synchronization_test.dart` |
| مزامنة العداد مع الخادم | تحتاج خادماً | نفسه، `app_controller.dart` | `GET odometer`، `trips?since` | `DATA-8` | `odometer_server_sync_test.dart` بخادم وهمي |
| خطة الصيانة | مكتملة ومؤكدة باختبارات آلية | `maintenance_*.dart` | العداد | `DATA-1` | `maintenance_planner_test.dart`، `maintenance_center_controller_test.dart`، `maintenance_plan_store_test.dart` |
| استعادة خطة الصيانة من الخادم | غير منفذة | `app_controller.dart:4709` | `GET maintenance-plan` | `DATA-1` | قراءة الكود |
| جمع خط الأساس | مكتملة ومؤكدة باختبارات آلية | `baseline_*.dart` | القراءة الحية | `DATA-9` | `baseline_collector_test.dart`، `baseline_controller_test.dart`، `baseline_store_test.dart`، `baseline_models_test.dart` |
| اعتماد خط الأساس | تحتاج خادماً | `baseline_controller.dart` | `baseline`، `baseline/collections` | `DATA-9` | قراءة الكود |
| محرك الصحة | مكتملة ومؤكدة باختبارات آلية | `health_analysis_engine.dart` | سجل الصحة | `DATA-7` | `health_analysis_engine_test.dart` |
| سجل الصحة المحلي | فيها مشاكل محتملة | `local_health_repository.dart` | `SharedPreferences` | `DATA-5`، `DATA-6` | `local_health_repository_test.dart` |
| التحقق من الإصلاح | منفذة دون اختبار | `app_controller.dart:3200` | فحص لاحق | — | قراءة الكود |
| تقارير PDF | فيها مشاكل محتملة | `report_service.dart` | تحليل الأعطال | `DATA-2`، `DATA-11` | `report_service_test.dart` (3 اختبارات)، `arabic_shaper_test.dart` |
| الحذف الشامل لبيانات مركبة | غير منفذة | — | — | `DATA-12` | قراءة الكود |

### الذكاء الاصطناعي

| الميزة | الحالة | الملفات | الاعتماديات | مشاكل معروفة | مستوى التحقق |
|---|---|---|---|---|---|
| خدمة تحليل الأكواد ومعالجة أخطائها | مكتملة ومؤكدة باختبارات آلية | `dtc_analysis_service.dart` | الخادم | `AI-5`، `AI-10` | `dtc_fault_insight_test.dart`، `ai_diagnostics_frontend_changes_test.dart` (خادم محاكى) |
| منع التكرار وترتيب الطلبات | مكتملة ومؤكدة باختبارات آلية | `app_controller.dart` | — | — | `diagnostic_fault_card_test.dart` |
| إلحاق التحليل بجلسة الفحص | فيها مشاكل محتملة | `app_controller.dart:2094` | السجل المحلي | `AI-1` | لا اختبار مباشر وُجد لحالة المعلّق/الدائم |
| البطاقة المختصرة والخطورة والمكوّنات والعلاقات | مكتملة ومؤكدة باختبارات آلية | `dtc_analysis_response_mapper.dart` وما يتبعه | — | `AI-11` | `dtc_fault_insight_test.dart`، `diagnostic_fault_card_test.dart` |
| التحليل متعدد الجلسات: التجميع والعرض | مكتملة ومؤكدة باختبارات آلية | `multi_session_aggregator.dart`، `ai_analysis_screen.dart` | السجل المحلي | `AI-6` | `multi_session_aggregator_test.dart`، `ai_reports_sync_screens_test.dart` |
| التحليل متعدد الجلسات: الإرسال والاستطلاع | تحتاج خادماً | `app_controller.dart:5109` | N1، N2 | `AI-6`، `AI-8` | العميل مختبر في `health_backend_api_test.dart`؛ دورة الاستطلاع في المتحكم بلا اختبار مباشر |
| تحليل السجل المحفوظ بالذكاء الاصطناعي | منفذة جزئياً | `record_ai_analysis.dart` | مسار غير موجود | `AI-12` | `record_ai_analysis_test.dart` بخدمة وهمية |
| المساعد: المحادثة والبث والاسترداد | تحتاج خادماً | `vehicle_assistant_controller.dart`، `health_backend_api.dart` | A1–A14 | `AI-2`، `AI-3`، `AI-7` | `ai_assistant_api_test.dart`، `vehicle_assistant_controller_test.dart` (خادم محاكى) |
| المساعد: السياق والاقتراحات المحلية | مكتملة ومؤكدة باختبارات آلية | `assistant_context_builder.dart` | بيانات محلية | — | `assistant_context_builder_test.dart` |
| المساعد: الواجهة والإجراءات | مكتملة ومؤكدة باختبارات آلية | `vehicle_assistant_screen.dart`، `assistant_navigation.dart` | — | `AI-2`، `AI-3` | `vehicle_assistant_screen_test.dart`، `quick_ai_navigation_test.dart`، `ai_response_condenser_test.dart` |
| درجة الصحة من الخادم | تحتاج خادماً | `app_controller.dart:4995`، `remote_health_score_card.dart` | N4–N6 | `AI-4`، `AI-9` | العرض والنماذج مختبران؛ منطق المتحكم بلا اختبار مباشر |
| الحدود المقترحة | تحتاج خادماً | `app_controller_monitoring.dart:889`، `local_alert_rules.dart:231` | LM3، VM8 | `AI-13` | تقييد الاقتراح مختبر في `sensor_anomaly_test.dart`؛ مسار الجلب بلا اختبار وُجد |
| البث على شبكة هاتف حقيقية | تحتاج اختباراً على جهاز حقيقي | — | خادم فعلي | — | غير متحقق منه |

### الخادم والمزامنة

| الميزة | الحالة | الملفات | الاعتماديات | مشاكل معروفة | مستوى التحقق |
|---|---|---|---|---|---|
| نواة `HealthBackendApi` (غلاف، أخطاء، إعادة، مشاركة) | مكتملة ومؤكدة باختبارات آلية | `lib/services/health_backend_api.dart` | `http` | `BE-8`، `BE-15` | `test/health_backend_api_test.dart` |
| تسجيل المركبة والبحث | تحتاج خادماً | `lib/services/vehicle_management_api.dart`، `lib/vehicle_details_repository.dart` | الخادم | `BE-1`، `BE-2` | `test/vehicle_management_api_test.dart`، `test/vehicle_details_repository_test.dart` |
| مزامنة المواصفات | تحتاج خادماً | نفسها و`lib/data/vehicle_spec_store.dart` | الصندوق | `BE-5` | `test/vehicle_spec_registration_test.dart` |
| شرح الأكواد | تحتاج خادماً | `lib/services/dtc_analysis_service.dart` | الخادم | `BE-2` | `test/dtc_analysis_test.dart`، `test/ai_diagnostics_frontend_changes_test.dart` |
| حفظ الجلسات وسجلها البعيد | تحتاج خادماً | `lib/data/remote_health_repository.dart` | الخادم | `BE-10`، `BE-11`، `BE-12` | `test/remote_health_repository_test.dart`، `test/vehicle_health_record_screen_test.dart` |
| صندوق الإرسال المؤجل | فيها مشاكل محتملة | `lib/data/pending_submission_queue.dart` | SharedPreferences | `BE-4`، `BE-13`، `BE-14` | `test/pending_submission_queue_test.dart`، `test/ai_reports_sync_screens_test.dart` |
| مزامنة الرحلات والعداد | تحتاج خادماً | `lib/controllers/app_controller.dart`، `lib/services/odometer_synchronization_service.dart` | الصندوق | — | `test/odometer_server_sync_test.dart`، `test/odometer_sync_integration_test.dart` |
| مزامنة خطة الصيانة | منفذة جزئياً | `lib/services/maintenance_center_controller.dart` | الصندوق | `BE-3` | `test/maintenance_center_controller_test.dart` |
| مزامنة التنبيهات والحدود والشذوذ | فيها مشاكل محتملة | `lib/controllers/app_controller_monitoring.dart` | الصندوق | `BE-6`، `BE-16` | `test/app_controller_monitoring_test.dart`، `test/sensor_anomaly_test.dart` |
| خط الأساس البعيد | تحتاج خادماً | `lib/services/baseline_controller.dart` | الخادم | — | `test/baseline_controller_test.dart` |
| درجة الصحة والتحليل المتعدد | تحتاج خادماً | `lib/models/backend_analysis.dart` | الخادم | `BE-11` | `test/backend_analysis_models_test.dart`، `test/multi_session_aggregator_test.dart` |
| المساعد الذكي (الشبكة) | تحتاج خادماً | `lib/services/health_backend_api.dart` | الخادم | — | `test/ai_assistant_api_test.dart`، `test/vehicle_assistant_controller_test.dart` |
| الصورة المخصصة | تحتاج خادماً | `lib/services/vehicle_image_repository.dart`، `lib/services/vehicle_image_processing.dart` | الصندوق | `BE-17`، `BE-18` | `test/vehicle_image_customization_test.dart` |
| الصورة الافتراضية والشعار | مكتملة ومؤكدة باختبارات آلية | `lib/services/vehicle_image_service.dart`، `lib/services/vehicle_logo_service.dart` | خدمات خارجية | — | `test/vehicle_image_service_test.dart`، `test/vehicle_logo_service_test.dart` |
| الكتالوج المضمّن وفك VIN | مكتملة ومؤكدة باختبارات آلية | `lib/services/vehicle_catalog.dart`، `lib/services/vin_decoder.dart` | NHTSA اختياري | `BE-7` | `test/vehicle_catalog_expansion_test.dart`، `test/vin_decoder_test.dart` |
| خريطة الشوارع | مكتملة ومؤكدة باختبارات آلية | `lib/services/street_tile_service.dart` | OpenStreetMap | — | `test/street_map_test.dart` |
| حسابات المستخدمين والمصادقة | تحتاج خادماً | `lib/controllers/auth_controller.dart`، `lib/services/session_http_client.dart` | الخادم | `BE-1` | `test/auth_test.dart`، `test/account_fleet_screens_test.dart` |
| إدارة الأسطول والصلاحيات | تحتاج خادماً | `lib/controllers/fleet_controller.dart`، `lib/services/access_policy.dart` | الخادم | `BE-1` | `test/fleet_test.dart`، `test/account_fleet_screens_test.dart` |
| حذف بيانات المركبة من الخادم | موثقة وغير منفذة | `lib/data/remote_health_repository.dart:510` | الخادم | `BE-9` | العميل فقط: `test/remote_health_repository_test.dart` |
| رفع مسارات GPS | موثقة وغير منفذة | — | المصادقة | — | — |

### الشاشات: الرئيسية والتشخيص والمراقبة

| الميزة | الحالة | الملفات | الاعتماديات | مشاكل معروفة | مستوى التحقق |
|---|---|---|---|---|---|
| الهيكل والتبويبات | مكتملة ومؤكدة باختبارات آلية | `lib/screens/main_shell.dart` | `AppController` | تعليق قديم | `test/ui_design_system_test.dart`، `test/tools_navigation_accent_test.dart`، `test/widget_test.dart` |
| بطاقة الترحيب وحركة الاتصال | تحتاج اختباراً على جهاز حقيقي | `lib/screens/home_screen.dart`، `lib/screens/home_widgets/home_connection.dart` | BLE | — | `test/home_hero_card_test.dart`، `test/home_screen_test.dart` |
| السحب للتحديث في الرئيسية | فيها مشاكل محتملة | `lib/screens/home_screen.dart` | BLE | `UIA-1` | قراءة الكود؛ لا اختبار |
| بطاقة المركبة والدوّار والأدوات المميزة | مكتملة ومؤكدة باختبارات آلية | `lib/screens/home_widgets/` | الصيانة، البيانات الحية | المشكلتان UIA-3 وUIA-4 | `test/vehicle_overview_carousel_test.dart`، `test/home_screen_test.dart`، `test/quick_ai_navigation_test.dart` |
| بطاقة العودة | مكتملة ومؤكدة باختبارات آلية | `lib/screens/home_widgets/smart_welcome_back_card.dart` | `UserLastActiveTracker` | — | `test/smart_welcome_back_test.dart` |
| اختيار مركبة وإضافتها | تحتاج خادماً | `lib/screens/home_screen.dart`، `lib/widgets/vehicle_spec_form.dart`، `lib/widgets/vehicle_picker.dart` | خادم المركبات، NHTSA، BLE للقراءة | المشاكل UIA-9 وUIA-12 وUIA-13 | `test/vehicle_selection_ui_test.dart`، `test/vehicle_registration_reads_test.dart`، `test/vehicle_catalog_expansion_test.dart` |
| تعديل المواصفات | مكتملة ومؤكدة باختبارات آلية | `lib/screens/home_widgets/vehicle_specs_editor.dart` | الكتالوج | — | `test/vehicle_selection_ui_test.dart`، `test/smart_welcome_back_test.dart` |
| صورة المركبة المخصصة | مكتملة ومؤكدة باختبارات آلية | `lib/screens/vehicle_image_editor.dart`، `lib/widgets/vehicle_image_card.dart` | `image_picker`، الخادم للمزامنة | `UIA-14` | `test/monitoring_ui_test.dart`، `test/vehicle_image_customization_test.dart`؛ الكاميرا تحتاج جهازاً |
| البيانات الحية | تحتاج اختباراً على جهاز حقيقي | `lib/screens/live_data_screen.dart`، `lib/widgets/live_gauge.dart` | الجمع المركزي | المشاكل UIA-5 وUIA-10 وUIA-11 | `test/live_data_screen_test.dart` |
| عرض الأعطال وتحليلها | تحتاج خادماً | `lib/screens/faults_screen.dart`، `lib/widgets/diagnostic_fault_card.dart` | `POST /api/analyze/dtc` | المشاكل UIA-2 وUIA-4 وUIA-6 | `test/diagnostic_fault_card_test.dart`، `test/dtc_fault_insight_test.dart` |
| رسائل نتيجة المسح وإطار التجميد من تبويب الأعطال | فيها مشاكل محتملة | `lib/screens/faults_screen.dart` | BLE | `UIA-2` | قراءة الكود؛ لا اختبار للمسار |
| تفاصيل العطل | تحتاج خادماً | `lib/screens/fault_details_screen.dart` | التحليل | `UIA-8` | `test/diagnostic_fault_card_test.dart` |
| الفحص الشامل وأنظمة المركبة | تحتاج اختباراً على جهاز حقيقي | `lib/screens/diagnostic_scanner_screen.dart`، `lib/screens/vehicle_systems_screen.dart` | BLE، فيرموير v2 | — | `test/diagnostic_scanner_screen_test.dart` |
| سجل الجلسات البعيد | تحتاج خادماً | `lib/screens/vehicle_diagnostic_history_screen.dart` | `RemoteHealthRecordRepository` | `UIA-15` | `test/record_ai_analysis_test.dart` (شاشة التفاصيل)؛ لا اختبار للقائمة |
| التحليل الذكي لسجل الجلسة | منفذة جزئياً | `lib/screens/vehicle_diagnostic_history_screen.dart`، `lib/services/record_ai_analysis.dart` | واجهة خادم غير مربوطة | الزر لا ينتج شيئاً أبداً | `test/record_ai_analysis_test.dart` يؤكد رسالة عدم التوفر |
| إدارة الجهاز وكشف البروتوكول | تحتاج اختباراً على جهاز حقيقي | `lib/screens/device_management_screen.dart`، `lib/screens/vehicle_connection_card.dart` | فيرموير 5.2.0 للكشف | — | `test/vehicle_connection_card_test.dart`، `test/vehicle_connection_tools_test.dart` |
| التنبيهات وتفضيلاتها | مكتملة ومؤكدة باختبارات آلية | `lib/screens/notifications_screen.dart` | `NotificationCenter` | المشاكل UIA-5 وUIA-7 وUIA-25 | `test/notifications_screen_test.dart`، `test/monitoring_ui_test.dart` |
| إعدادات المراقبة | تحتاج اختباراً على جهاز حقيقي | `lib/screens/monitoring_settings_screen.dart` | الخدمة الأمامية على Android، أذونات | `UIA-16` | `test/monitoring_ui_test.dart` |
| الواجهة الإنجليزية | منفذة جزئياً | كل الشاشات | — | `UIA-17` | قراءة الكود |

### الشاشات: السجلات والصحة والتقارير

| الميزة | الحالة | الملفات | الاعتماديات | مشاكل معروفة | مستوى التحقق |
|---|---|---|---|---|---|
| سجل الرحلات والتفاصيل | مكتملة ولها اختبارات آلية؛ تحتاج اختباراً على جهاز حقيقي | `lib/screens/trips_screen.dart`، `lib/screens/trip_details_cards.dart` | `TripLogController`، `outbox` | `UIB-2`، `UIB-3`، `UIB-4`، `UIB-21` | قراءة الكود؛ `test/trips_screen_test.dart`، `test/trip_route_ui_test.dart` |
| مسار الرحلة وخريطة الشوارع | مكتملة ولها اختبارات آلية؛ تحتاج إنترنت وجهازاً حقيقياً | `lib/screens/trip_route_screen.dart`، `lib/screens/trip_street_layer.dart` | `TripRouteTrackingService`، `StreetTileService` | `UIB-14` | قراءة الكود؛ `test/trip_route_ui_test.dart`، `test/street_map_test.dart` |
| مركز الصيانة | مكتملة ولها اختبارات آلية | `lib/screens/maintenance_center_screen.dart` | `MaintenanceCenterController`، `odometerSync` | `UIB-3`، `UIB-4`، `UIB-5`، `UIB-7`، `UIB-21` | قراءة الكود؛ `test/maintenance_center_screen_test.dart`، `test/odometer_sync_integration_test.dart` |
| خط الأساس | منفذة؛ نتائج الخادم تحتاج خادماً | `lib/screens/baseline_screen.dart` | `BaselineController` | `UIB-3`، `UIB-5`، `UIB-20` | قراءة الكود؛ اختبار عرض في `test/baseline_controller_test.dart` |
| صحة المركبة | منفذة؛ لا اختبار لإجراءات الشاشة | `lib/screens/health_screen.dart` | `AppController`، `printing` | `UIB-1`، `UIB-4`، `UIB-6`، `UIB-7`، `UIB-8`، `UIB-20`، `UIB-23` | قراءة الكود؛ يُفتح فقط لاختبار زر المعلومات في `test/trip_route_ui_test.dart` |
| درجة الخادم | مكتملة ولها اختبارات آلية؛ تحتاج خادماً | `lib/widgets/remote_health_score_card.dart` | `refreshRemoteHealthScore` | `UIB-5`، `UIB-8` | قراءة الكود؛ `test/ai_reports_sync_screens_test.dart` |
| سجل صحة الخادم | مكتملة ولها اختبارات آلية؛ تحتاج خادماً | `lib/screens/vehicle_health_record_screen.dart` | `RemoteHealthRecordRepository` | `UIB-9`، `UIB-10` | قراءة الكود؛ `test/vehicle_health_record_screen_test.dart` |
| سجل التشخيص المحلي | منفذة؛ الاختبار يغطي الفتح والرجوع فقط | `lib/screens/history_screen.dart` | `historyRepository` | `UIB-11`، `UIB-16` | قراءة الكود؛ `test/quick_ai_navigation_test.dart` |
| مركز التقارير | مكتملة ولها اختبارات آلية للإتاحة | `lib/screens/reports_center_screen.dart` | `ReportService` | `UIB-17` | قراءة الكود؛ `test/ai_reports_sync_screens_test.dart` |
| معاينة التقرير وخياراته | منفذة دون اختبار | `lib/screens/report_preview.dart` | `printing` | `UIB-12` | قراءة الكود فقط |
| حالة المزامنة | مكتملة ولها اختبارات آلية؛ الإرسال يحتاج خادماً | `lib/screens/sync_status_screen.dart` | `PendingSubmissionQueue` | `UIB-2`، `UIB-3`، `UIB-4` | قراءة الكود؛ `test/ai_reports_sync_screens_test.dart` |
| الإعدادات | منفذة؛ الاختبار يغطي تقليل الحركة فقط | `lib/screens/settings_screen.dart` | `SharedPreferences` | `UIB-13`، `UIB-22` | قراءة الكود؛ `test/ui_design_system_test.dart` |
| واجهات المساعد الذكي | مكتملة ولها اختبارات آلية؛ تحتاج خادماً | `lib/screens/vehicle_assistant_screen.dart`، `lib/widgets/assistant_components.dart` | `VehicleAssistantController` | `UIB-3`، `UIB-4`، `UIB-11`، `UIB-23` | قراءة الكود؛ `test/vehicle_assistant_screen_test.dart`، `test/diagnostic_fault_card_test.dart` |
| التحليل الذكي للجلسات | مكتملة ولها اختبارات آلية؛ تحتاج خادماً | `lib/screens/ai_analysis_screen.dart` | `submitMultiSessionAnalysis` | `UIB-3`، `UIB-11`، `UIB-15` | قراءة الكود؛ `test/ai_reports_sync_screens_test.dart` |
| معلومات الصفحات | مكتملة ولها اختبارات آلية | `lib/widgets/page_information.dart` | — | — | قراءة الكود؛ `test/trip_route_ui_test.dart` |
| نظام التصميم والحركة | منفذ، وفيه مشاكل محتملة في الوضع الداكن | `lib/theme/*`، `lib/widgets/app_motion.dart` | — | `UIB-3`، `UIB-4`، `UIB-5`، `UIB-12`، `UIB-18`، `UIB-19`، `UIB-22` | قراءة الكود؛ `test/ui_design_system_test.dart`، `test/tools_navigation_accent_test.dart`، `test/app_motion_test.dart` |
| الواجهة الإنجليزية وLTR | منفذة جزئياً وغير قابلة للوصول | `lib/main.dart:64` والملفات المذكورة في قسم اللغة | لا يوجد اختيار لغة | `UIB-14` | قراءة الكود؛ اختبارات تضبط `Locale('en')` يدوياً |

<a id="s19"></a>

## 19. تقييم الأمان والخصوصية

### الخلاصة الأمنية

| المجال | الوضع الفعلي | أهم المشاكل |
|---|---|---|
| المصادقة والتفويض | جاهزة في التطبيق (2026-12-17) وإلزامية. **الخادم يطلبها منذ 2026-12-17.** لم يُجرَّب تسجيل حقيقي | `BE-1`، `AI-14` |
| بلوتوث الجهاز | بلا اقتران أو تشفير أو مصادقة، والأوامر الحساسة متاحة لأي متصل | `FW-1` |
| رفع البيانات من الجهاز | مفعّل افتراضياً عبر UDP غير مشفّر إلى خادم المصنّع عند توفر شريحة أو شبكة Wi-Fi محفوظة | `FW-20` |
| تخزين الهاتف | نص غير مشفّر في `SharedPreferences` وملفات التطبيق، والنسخ الاحتياطي لـ Android غير معطّل | `DATA-3`، `CORE-24` |
| تقارير PDF | إخفاء رقم الهيكل لا يشمل قسم السجل المحفوظ | `DATA-2`، `UIB-6` |
| السجلات | رقم الهيكل وأوامر الجهاز تُكتب في السجل، ومنه كلمة مرور Wi-Fi إن طُلبت يدوياً. الإحداثيات محجوبة | `BE-7`، `CORE-24`، `OBD-20` |
| الموقع | يُسجَّل تلقائياً مع كل رحلة دون سؤال (قرار المالك 2026-12-16)، ولا يُرسل إلى خادم المشروع أو المساعد | يلزم ذكره في سياسة الخصوصية |
| توقيع الإصدار | Android موقّع بمفتاح التصحيح، والمعرّف `com.example.*` | `CORE-23`، `BE-20` |
| الأسرار في الكود | لم يُعثر على مفاتيح أو كلمات مرور في `lib/` وملفات المنصات عند البحث النصي | — |

لا توجد في المستودع سياسة خصوصية. النشر في المتاجر يحتاجها، خاصة مع الموقع ورقم الهيكل وخدمة الخلفية.

### التقييم التفصيلي للشبكة والتخزين

**المصادقة.** منذ 2026-12-17 في التطبيق تسجيل دخول وحسابات وصلاحيات أسطول: الرمز في Keychain أو Keystore، ويضيفه `SessionHttpClient` إلى عنوان الخادم وحده، ولكل حساب تخزين مستقل. الخادم الحي يرفض الطلبات بلا رمز (401)، فالمزامنة تحتاج حساباً وبيانات الهاتف تبقى متاحة بدونه. عقد الخادم في `AUTHENTICATION_AND_FLEET_MANAGEMENT_BACKEND_REQUIREMENTS.md`.

**الملكية.** تحقق العميل يمنع خلط المركبات بالخطأ ولا يحمي من مهاجم: `_requirePayloadVehicle` يرفض جسماً لمركبة أخرى، وردود المساعد والصورة والتحليل والجلسة تُطابَق بالمركبة. لكن اختيار أي نتيجة بحث يمنح التطبيق قراءة سجلها والكتابة فيه. بالتالي من يعرف جزءاً من اسم مركبة يصل إلى VIN الخاص بها وأعطالها ورحلاتها ومحادثاتها، ما دام الخادم لا يطبق الملكية. هذا مستنتج من عقد الوثائق وغياب أي رمز، ولم يُختبر على الخادم.

**النقل.** كل العناوين الافتراضية HTTPS. الحظر الصريح لغير HTTPS موجود في المساعد (`lib/services/health_backend_api.dart:1187`) وتنزيل الصور (`:791`) فقط؛ بقية الطلبات تقبل `http://` إن بُني التطبيق بعنوان كذلك. لا تثبيت شهادات. لا `usesCleartextTraffic` ولا `networkSecurityConfig` في `android/app/src/main/AndroidManifest.xml`، ولا استثناءات ATS في `ios/Runner/Info.plist`، فتنطبق افتراضات النظام التي تمنع HTTP الصريح في إصدارات Android الحديثة وiOS.

**الأسرار.** البحث بالأنماط الشائعة للمفاتيح والرموز وكلمات المرور في `lib/` و`tool/` و`android/app` و`ios/Runner` لم يجد سراً. لا استدعاء مباشر لأي نموذج ذكاء اصطناعي من التطبيق.

**ما يغادر الهاتف:**

| البيانات | الوجهة | ملاحظة |
|---|---|---|
| VIN | الخادم: تسجيل المركبة، معامل `vin` في رابط البحث، جلسة الفحص، التحليل متعدد الجلسات | وجوده في الرابط يعني ظهوره في سجلات الخادم والوسطاء |
| VIN | NHTSA | تلقائي لأرقام أمريكا الشمالية. نص الإفصاح في `lib/screens/home_screen.dart:1198` قرب زر البحث، لا كموافقة مسبقة |
| اسم المركبة والماركة والمواصفات والعداد | الخادم؛ والماركة والموديل والسنة إلى Wikimedia وjsDelivr وNHTSA | — |
| ردود ECU الخام (`rawRecords`) | الخادم مع كل جلسة | قد تحتوي رد VIN الخام |
| أوقات الرحلات ومسافاتها وسرعاتها | الخادم تلقائياً | تكشف نمط التنقل زمنياً دون مكان |
| الموقع GPS | **لا يُرسل**؛ ملف لكل رحلة في `Application Support/trip_routes` | قرار موثق في `lib/models/trip.dart:428` |
| المنطقة المعروضة على الخريطة | OpenStreetMap | بعد موافقة تشرح ذلك |
| ملاحظات المستخدم | `userNotes` مع الجلسة والتحليل المتعدد؛ ملاحظات بنود الصيانة مع الخطة؛ رسائل المساعد وتعليق التقييم | نص حر |
| صورة المركبة | الخادم | بلا EXIF؛ قد تظهر فيها لوحة الأرقام |
| معرّف الجهاز البلوتوث | لا يُرسل كحقل مستقل؛ `adapterName` ضمن الجلسة | — |

**التخزين المحلي.** كل شيء نص واضح: SharedPreferences (المركبة المختارة مع VIN، الصندوق بحمولاته، جلسات الفحص، الرحلات، التنبيهات، ومفاتيح مخزن NHTSA التي تحمل VIN في اسمها) وملفات `trip_routes` بالإحداثيات. لا تشفير ولا `flutter_secure_storage`. لا `allowBackup="false"` في `AndroidManifest.xml`، فالافتراضي في Android يسمح بنسخ هذه البيانات احتياطياً.

**السجلات.** `AppController.log` (`lib/controllers/app_controller.dart:736`) يكتب عبر `debugPrint` ويضيف إلى سجل داخل التطبيق يُعرض وقابل للنسخ (`lib/screens/device_management_screen.dart:852`). تُكتب VIN كاملة عند التسجيل والاختيار (`:473`، `:545`). `debugPrint` لا يُعطَّل تلقائياً في بناء الإصدار.

**التحقق من المدخلات.** جيد: VIN بتعبير منتظم، الأرقام `isFinite`، معرّفات المسار مرمّزة بـ `Uri.encodeComponent`، أسماء الملفات بقائمة بيضاء، حدود للحجم والبكسلات، وحذف محارف التحكم من نصوص المساعد. ردود الخادم تُقرأ بتسامح مع إسقاط القيم خارج النطاق. لا يوجد حد لحجم الرد: أجسام الردود تُحمَّل كاملة في الذاكرة قبل فحصها، حتى في تنزيل الصورة.

**الحذف.** «حذف سجل صحة المركبة» محلي فقط، ونصه يقول ذلك. لا توجد في التطبيق طريقة لحذف بيانات المركبة من الخادم، مع أن `deleteVehicleData` مكتوبة.

<a id="s20"></a>

## 20. تقييم جودة الكود

### نقاط القوة

- منطق المجال مفصول عن الواجهة وقابل للحقن والاختبار (`clock` و`preferencesLoader` و`client` في معظم الخدمات).
- تعليقات عربية تشرح **سبب** القرار، لا ما يفعله السطر فقط.
- `flutter analyze` نظيف على `lib` و`test`، ولا توجد علامات `TODO` أو `FIXME` في `lib`.
- كل ملفات `lib` مستوردة، ولم يظهر في الفحص الآلي صنف عام بلا استخدام داخل `lib` سوى بدائل التخزين في الذاكرة المخصصة للاختبار.

### نقاط الضعف المعمارية

| الموضوع | الوصف | الأثر | المرجع |
|---|---|---|---|
| متحكم مركزي ضخم | `AppController` يقارب 7,300 سطر مع جزئيه، ويملك كل الخدمات والحالة | صعوبة الفهم والتعديل، وتداخل الحالات بين المركبات | `lib/controllers/` |
| إعادة بناء عامة | كل إشعار من المتحكم يعيد بناء كل ما يقرأه، ومنه جذر التطبيق. في `lib` 239 استدعاء `notifyListeners` | استهلاك معالج وبطارية | `CORE-4`، `UIA-11` |
| حالة مرتبطة بالمركبة موزعة | التصفير عند تبديل المركبة يدوي ومبعثر | تسرب قيم بين مركبتين | `CORE-5`، `CORE-6`، `AI-8` |
| تخزين كبير في `SharedPreferences` | قوائم JSON كاملة تُعاد كتابتها مع كل دفعة | بطء وخطر فقد بيانات | `DATA-5`، `DATA-6`، `CORE-12` |
| أربعة عملاء شبكة | عناوين ومهل وتصنيف أخطاء مختلفة | سلوك غير متسق | `BE-2`، `BE-5` |
| ملفات كبيرة | 9 ملفات تتجاوز 1,800 سطر | صعوبة المراجعة | [القسم 10](#s10) |
| لا CI | الفحوص يدوية | قد تمر أخطاء | — |

### التكرار والكود غير المستخدم

| الموضوع | الموقع |
|---|---|
| مساران مختلفان لمسح الأكواد، وكود PDF مكرر | `UIA-18` |
| خمس نسخ من حوار «بعض الشروحات غير متاحة»، ولافتات وشرائح خاصة رغم وجود المشترك | `UIB-17` |
| مصنّفان للأكواد، وأربعة محللات خطورة | `OBD-21`، `AI-11` |
| سجل صيانة يُدخل من شاشتين | `UIB-7` |
| بقايا بعد جعل التسجيل تلقائياً: `setAutoRecord`، و`TripRouteTrackingService.setEnabled`، وفرع `TripCompleteness.partial` | `DATA-15` |
| زر تحليل السجل المحفوظ بلا خدمة حقيقية | `AI-12` |
| نسخ فيرموير قديمة في جذر المشروع | [القسم 13](#s13) |

حذف أي منها يحتاج موافقة المالك حسب `Rules.md`.

### الأداء والبطارية والمؤقتات

- في `lib` سبعة مؤقتات دورية و17 اشتراك `listen`. جردها الكامل بالمالك والفاصل ونقطة الإلغاء في [القسم 4](#s4).
- أكبر مستهلكي المعالج: إعادة البناء العامة (`CORE-4`)، وإعادة تحليل 4000 قراءة مع كل دفعة (`DATA-6`)، وإعادة فهرسة التاريخ كل ثانية في البيانات الحية (`UIA-11`).
- أكبر مستهلكي البطارية: الخدمة الأمامية وقفل التشغيل يبقيان ما دام البلوتوث متصلاً حتى لو كانت السيارة مطفأة (`CORE-11`). محاولة إعادة الاتصال كل 60 ثانية تستمر بلا حد والتطبيق مفتوح.
- لم يُقس أي من ذلك على هاتف.

### سباقات التنفيذ المؤكدة في الكود

`CORE-3` (توقف جمع الحساسات بعد تبديل المركبة)، و`CORE-6` (فقد التسجيلات الحية)، و`OBD-2` (علم الإلغاء المشترك)، و`AI-3` (تحميل لا ينتهي)، و`AI-4` (درجة صحة مركبة سابقة).

<a id="s21"></a>

## 21. المشاكل المكتشفة والقيود التقنية

عدد المشاكل المسجّلة **174** في ثمانية مجالات، وبعضها يصف السبب نفسه من زاويتين. الجدول الأول يوحّد الحرجة والعالية بعد دمج المكرر. الجداول التالية كاملة بالأثر والحل المقترح. لم يُصلح أي منها، لأن المهمة توثيق فقط.

### المشاكل الحرجة والعالية بعد الدمج

| # | المشكلة | الأولوية | الأرقام |
|---|---|---|---|
| 1 | 12 قاعدة تنبيه من 26 (البطارية، الشحن، الوقود، الخليط، MAF، ضغط الوقود) لا تنطلق مع فيرموير v2، لأن القيمة لا تأتي في كل دورة والعدّاد يُصفَّر عند غيابها | حرجة | `CORE-1` |
| 2 | السحب للتحديث في الرئيسية يقطع حالة الاتصال | حرجة | `UIA-1` |
| 3 | لا مصادقة ولا ملكية على الخادم (التطبيق جاهز) | حرجة | `BE-1`، `AI-14` |
| 4 | BLE الجهاز مفتوح بلا اقتران | حرجة | `FW-1` |
| 5 | الجهاز يدخل السكون بعد 180 ثانية دون حركة حتى والمحرك يعمل، ثم يعيد التشغيل ويقطع البلوتوث | عالية | `FW-2` |
| 6 | رفع بيانات المركبة إلى خادم المصنّع مفعّل افتراضياً | عالية | `FW-20` |
| 7 | نجاح مسح الأكواد يُعلن قبل التنفيذ، وشاشة الأعطال تنسبه إلى «فحص فعلي» لم يحدث | عالية | `FW-3`، `OBD-11`، `UIA-6` |
| 8 | الرد «لا أكواد» يأتي حتى دون اتصال بالسيارة في أوامر v1 | عالية | `FW-4` |
| 9 | إلغاء الفحص الشامل على CAN يضيع النتائج ويوقف القراءة الحية | عالية | `OBD-1`، `OBD-2` |
| 10 | الفحص الدوري يعدّ فشل Mode 07 أو 0A اختفاءً للعطل | عالية | `OBD-3` |
| 11 | لا يُتحقق من رقم الهيكل بعد أول اتصال، فتُسجَّل بيانات سيارة تحت أخرى | عالية | `CORE-2`، `OBD-12` |
| 12 | جمع الحساسات قد يتوقف بعد تبديل المركبة | عالية | `CORE-3` |
| 13 | حالة MIL وتعديل الوقود تنتقل إلى المركبة التالية | عالية | `CORE-5` |
| 14 | فقد التسجيلات الحية عند تبديل المركبة أثناء التسجيل | عالية | `CORE-6` |
| 15 | إعادة بناء واسعة ومعالجة ثقيلة على خيط الواجهة | عالية | `CORE-4`، `CORE-12`، `DATA-6`، `UIA-11` |
| 16 | هاتف جديد يرفع خطة صيانة فارغة، والبنود لا تُستعاد | عالية | `DATA-1`، `BE-3` |
| 17 | إخفاء رقم الهيكل في PDF غير كامل | عالية | `DATA-2`، `UIB-6` |
| 18 | تلف سجل الصحة يُقرأ فارغاً ثم يُكتب فوقه | عالية | `DATA-5` |
| 19 | الرحلة تعتمد على دوران المحرك وحده، فلا تناسب الهجينة والكهربائية | عالية | `DATA-4` |
| 20 | تحليل الأكواد لا يُحفظ مع الفحص عند وجود كود معلّق أو دائم غير مخزّن | عالية | `AI-1` |
| 21 | تبويب المساعد يفرغ بعد تبديل المركبة | عالية | `AI-2` |
| 22 | نتيجة مسح الأكواد وقراءة إطار التجميد لا تظهر في تبويب الأعطال | عالية | `UIA-2` |
| 23 | ~~تغيير عنوان الخادم يشمل عميلين فقط من أربعة~~ حُلّ 2026-12-17 | عالية | `BE-2`، `AI-5` |
| 24 | امتلاء صندوق الإرسال يحذف رحلات وفحوصاً لم تُرسل | عالية | `BE-4`، `UIB-2` |
| 25 | حذف سجل الصحة لا يشمل الخادم ولا بقية بيانات المركبة | عالية | `BE-9`، `DATA-12` |
| 26 | النسخ الاحتياطي لـ Android غير معطّل رغم رقم الهيكل والمسارات | عالية | `DATA-3`، `BE-19`، `CORE-24` |
| 27 | الإصدار موقّع بمفتاح التصحيح ومعرّفه قالب | عالية | `CORE-23`، `BE-20` |

البنود 1 و3 و7 و9 إلى 14 و16 و18 إلى 21 و24 روجعت مرة ثانية في الكود بعد تسجيلها، والبند 1 أُثبت بتجربة.

### نواة التطبيق والمراقبة

| # | الوصف | الموقع | الأثر | الحل المقترح | الأولوية |
|---|---|---|---|---|---|
| `CORE-1` | قواعد الجهد والوقود والخليط وMAF وضغط الوقود الصفري لا تنطلق مع فيرموير v2. المقيّم يُصفّر العدّاد حين تغيب القيمة عن اللقطة، بينما يُقرأ `BATT` في الدورات الزوجية فقط وPIDs «المتوسطة» كل ثلاث دورات. وإن دعمت المركبة PID 42 يتبدل مصدر الجهد كل دورة فتُصفَّر عدّادات الجهد ونافذة التذبذب. | `local_alert_rules.dart:694, 778-786`؛ `app_controller.dart:5440-5464, 5590` | 12 قاعدة من 26 لا تصدر تنبيهاً على الفيرموير المستهدف: البطارية، والشحن، والوقود المنخفض، وخليط الوقود. و`fuel_drop` ينطلق ولا يُحل. الاختبارات لا تكشف ذلك لأنها تمرر القيمة في كل لقطة. | عدّ القراءات المتتالية **للحساس نفسه** لا اللقطات: عند غياب القيمة يبقى العدّاد ما لم تتجاوز الفجوة حداً زمنياً. وتثبيت مصدر جهد واحد. وإضافة اختبار يمر بـ `monitor.sensorTick`. | عالية |
| `CORE-2` | لا يُتحقق من VIN عند الاتصالات اللاحقة. VIN يُقرأ تلقائياً في الفحص الأول فقط، ثم يمنعه علم محفوظ لكل هوية. | `app_controller.dart:2742-2744, 934-940` | نقل الجهاز إلى سيارة أخرى مع بقاء الاختيار القديم يسجل أعطالها وقراءاتها ورحلاتها وعدادها تحت المركبة الخطأ بصمت. | قراءة VIN بأولوية منخفضة بعد كل اتصال وقبل بدء المراقبة، مع السماح بالمتابعة إن لم توفره السيارة. | عالية |
| `CORE-3` | توقف جمع الحساسات بعد تبديل المركبة أثناء دورة جارية. `refresh()` لا يجدول لأن `_sensorInFlight` مرفوع، و`sensorTick` لا يعيد الجدولة لأن المفتاح تغيّر، ولا يستدعي `refresh()` كما يفعل `dtcTick`. | `vehicle_monitor.dart:179, 303-308` (قارن بالسطر 276) | مع v2 يعود الجمع عند أول `STAT?` (حتى نحو 20 ث). ومع الفيرموير القديم لا يوجد استطلاع، فقد يبقى متوقفاً حتى إعادة اتصال أو تغيير إعداد أو العودة للتطبيق. | إضافة `else if (!_disposed) refresh();` في `finally`، واختبار مماثل لاختبار فحص الأعطال. | عالية |
| `CORE-4` | عاصفة إعادة بناء. كل أمر BLE يكتب رسائل سجل تنتج إشعاراً كل 300 مللي ثانية، وكل دورة حية تشعر أيضاً. `ObdScannerApp` نفسه تابع لـ `AppScope`، فيُعاد بناء `MaterialApp` وسمتين كاملتين، و`MainShell`، وأربع شاشات تبويب تابعة للمتحكم تبقى حية داخل `IndexedStack` ولو لم تكن معروضة (الرئيسية، والأعطال، والصحة، والإعدادات). | `main.dart:55-63`؛ `app_controller.dart:959-972, 3452-3455`؛ `main_shell.dart:189` | حمل معالج وبطارية مستمر أثناء الاتصال. | فصل سجل التصحيح في `ValueNotifier` خاص، وتخزين `ThemeData` كثابت، والاستماع الجزئي (`ListenableBuilder` على خدمات محددة أو `InheritedModel`). | عالية |
| `CORE-5` | حالة MIL وقيم STFT/LTFT لا تُصفَّر عند تبديل المركبة ولا تُحدَّث في الفحص التلقائي. | `app_controller.dart:2609, 2643-2649, 840-843`؛ `app_controller_assistant.dart:223` | جلسة المركبة الجديدة، وتقريرها، ومرفق المساعد قد تحمل حالة لمبة أو تعديل وقود من المركبة السابقة أو من فحص قديم. | تصفير `_lastMilStatus` و`_reportMilStatus` و`_liveStft` و`_liveLtft` و`_readings` في `_onActiveVehicleChanged`، وربط MIL بوقت ومركبة. | عالية |
| `CORE-6` | فقد التسجيلات الحية المحفوظة عند تبديل المركبة أثناء التسجيل. `stopLiveRecording` ينتظر `SharedPreferences` ثم يرمّز `_liveRecordings` بعد أن أفرغها `_onActiveVehicleChanged`، ويكتبها تحت مفتاح المركبة القديمة. | `app_controller.dart:5778-5780` مع `3401, 3796` | تُستبدل تسجيلات المركبة السابقة المحلية (حتى 20) بقائمة فارغة. النسخة في صندوق الإرسال تبقى للتسجيل الأخير فقط. | ترميز النص قبل أول `await`. | عالية |
| `CORE-7` | السرعة القديمة تبقى بعد توقف الجمع والبلوتوث متصل. `_syncLiveCollection` يطفئ `_liveEnabled` دون تصفير `_liveSpeed`، و`vehicleInMotion` لا يتحقق من حداثتها خلافاً لتعليقه. | `app_controller_monitoring.dart:427-430`؛ `app_controller.dart:340` | إن توقف الجمع أثناء السير (إيقاف المستخدم، أو صمت ECU) تبقى المركبة «متحركة»: تُخفى التنبيهات المتوسطة ورسالة العودة، ويُمنع مسح الأكواد حتى الفصل. | حساب الحركة من `_fresh(speed, now)`، وتصفير القيم عند التوقف. | متوسطة |
| `CORE-8` | VIN محفوظ يمنع التشخيص بعد انتقال غير مقصود. `_vin` لا يُمسح عند الانقطاع المفاجئ أو الاتصال بجهاز آخر، وقراءة VIN الجديدة نفسها ممنوعة بحارس `canDiagnose`. | `app_controller.dart:1065, 692-699, 1129` | من قرأ VIN السيارة الأولى ثم انقطع واختار سيارة ثانية واتصل بها يُحجب حتى يضغط «فصل» أو يعيد التشغيل. | مسح `_vin` عند كل انتقال إلى `connected`. | متوسطة |
| `CORE-9` | مؤشر مزامنة تنبيهات الخادم واحد لكل المركبات ويستخدم ساعة الهاتف. | `app_controller.dart:4949-4959` | بعد مزامنة المركبة «أ» لا تُجلب في الجلسة نفسها تنبيهات «ب» الأقدم من وقت مزامنة «أ». وساعة متقدمة تُفوّت تنبيهات. | خريطة مؤشرات لكل مركبة، واستخدام وقت الخادم. | متوسطة |
| `CORE-10` | اللافتة الحرجة لا تُحدَّث عند تبديل المركبة، لأنها تستمع إلى `notificationCenter` فقط بينما تعتمد على `healthVehicleId`. | `main.dart:127, 204-221` | تحذير «أوقف المركبة» يبقى معروضاً فوق مركبة أخرى، أو لا يظهر تحذير المركبة المختارة. | إعادة المزامنة عند تغيّر المركبة النشطة. | متوسطة |
| `CORE-11` | الخدمة الأمامية وقفل التشغيل يستمران ما دام البلوتوث متصلاً ولو كانت ECU صامتة أو الجهاز في الاستعداد. | `app_controller_monitoring.dart:1006-1015`؛ `background_monitor_host.dart:104` | سيارة متوقفة قرب المنزل وجهاز موصول بالكهرباء: استنزاف بطارية الهاتف بلا مراقبة فعلية. | تطبيق مهلة العشر دقائق نفسها على غياب استجابة ECU. | متوسطة |
| `CORE-12` | كل دفعة قراءات (نحو 30-60 ث أثناء القيادة) تفك قائمة تصل إلى 4000 عنصر من JSON وتعيد كتابتها كاملة في `SharedPreferences`، ثم تعيد حساب تقييم الصحة على 4000 قراءة في الـ isolate الرئيسي. | `local_health_repository.dart:394-420`؛ `app_controller.dart:3093-3101` | تقطّع محتمل وكتابة تخزين زائدة، وتزداد كلفة الإقلاع لأن `SharedPreferences` يحمّل كل شيء. | قاعدة بيانات محلية بإلحاق تدريجي، وحساب التقييم عند الحاجة أو في isolate. | متوسطة |
| `CORE-13` | تغيير الحدود يترك الإشعار معلّقاً. `_liveAlerts.reset` يُستدعى دون `markActive`، فيعدّ المتتبع الحلقة متعافية بلا دليل بينما يبقى إشعارها غير محلول. | `app_controller_monitoring.dart:320, 909` | لافتة حرجة لا تزول بعد رفع الحد حتى الإقرار أو إعادة الاتصال. | استدعاء `markActive` بعد التصفير، أو حل الحالات التي لم تعد تتجاوز الحد. | متوسطة |
| `CORE-14` | `dedupeKey` لا يُضبط عند إنشاء الحلقة، بل عند التصاعد فقط. | `sensor_anomaly_tracker.dart:243-262` (قارن 274) | إن حُذف الإشعار أو كُبت ثم انقطع الاتصال، تُعلَّم الحلقة «متعافية» عند أول قراءة بلا تحقق. | تمرير `dedupeKey: candidate.dedupeKey` عند الإنشاء. | منخفضة |
| `CORE-15` | تنبيهات الأعطال التي يكبتها حد المعدّل لا تُعاد. الفحص ينشرها مرة واحدة ثم تصبح الأكواد «معروفة». | `notification_center.dart:408-413`؛ `app_controller.dart:4276-4301` | فحص يكشف أكثر من 5 أكواد غير حرجة جديدة يُنبّه لخمسة فقط، وقد يُفقد منها المرتفع. الأكواد نفسها تبقى في القائمة والسجل. | تجميع أكواد الفحص الواحد في إشعار واحد، أو استثناء الخطورة المرتفعة من الحد. | متوسطة |
| `CORE-16` | إرسال نافذة خط الأساس يُغلق حلقات الانحراف ويكتب «عاد المتوسط قريباً من المرجع»، لأن النافذة الجديدة فارغة. وتصبح النافذة المنحرفة هي المرجع الجديد. | `baseline_collector.dart:529-548`؛ `sensor_anomaly_tracker.dart:383-391`؛ `app_controller_monitoring.dart:474` | رسالة تعافٍ غير صحيحة، وتطبيع الانحراف. | التمييز بين «بيانات غير كافية» و«عاد طبيعياً»، وعدم إغلاق الحلقة إلا بعينات كافية. | متوسطة |
| `CORE-17` | حذف إشعار محلي رُفع إلى الخادم لا يُسجَّل في قائمة المحذوف، ولا يُرسل الحذف. | `notification_center.dart:632, 645-647` | محتمل: يعود الإشعار في أول مزامنة بعد إعادة التشغيل بمصدر `backend` إن أعاده الخادم. | تذكّر معرّفات كل ما رُفع، ودعم الحذف في الواجهة الخلفية. | متوسطة |
| `CORE-18` | التذكير يشمل كل المركبات، وعدّاده في الذاكرة فقط. | `alert_dispatcher.dart:138-157` | بعد كل تشغيل قد يُذكَّر المستخدم ثلاث مرات بتنبيه قديم لمركبة غير نشطة. | حفظ العدّاد، وتقييد التذكير بالعمر أو بالمركبة النشطة. | منخفضة |
| `CORE-19` | لا معالج أخطاء عام، و`loadPreferences` بلا حماية قبل `runApp`. والخروج إلى الخلفية لا يفرّغ قراءات الصحة ولا خط الأساس، و`flushHealthReadings` يفقد الدفعة إن فشلت الكتابة. | `main.dart:20-31`؛ `app_controller_monitoring.dart:184-188`؛ `app_controller.dart:3090-3107` | أخطاء الإنتاج غير مرئية، وفقد ما يصل إلى دقيقة من القراءات عند قتل التطبيق. | `runZonedGuarded` و`FlutterError.onError`، وإضافة التفريغ عند المغادرة، وإرجاع الدفعة عند الفشل. | متوسطة |
| `CORE-20` | سجل الفحوص العام بلا معرّف مركبة، و`lastDtcScanTime` مشتق منه. | `lib/models.dart:32`؛ `app_controller.dart:799-802` | شاشة الأعطال قد تعرض للمركبة الحالية وقت فحص مركبة أخرى، والسجل يخلط المركبات. | إضافة `vehicleId` إلى `InspectionRecord`. | متوسطة |
| `CORE-21` | تعطيل الاهتزاز وحده لا يعمل على Android: عند تفعيل الصوت تُختار قناة الحرج أو التحذير وكلتاهما تهتز. | `system_notifier.dart:290-292` | تفضيل المستخدم لا يُحترم. | قناة إضافية «صوت بلا اهتزاز». | منخفضة |
| `CORE-22` | الواجهة الإنجليزية غير قابلة للوصول رغم وجود نصوصها، وRTL مثبّت في الجذر. | `main.dart:64, 79` | كود لا يُستخدم في الإنتاج، ومتطلب LTR غير محقق. | إعداد لغة محفوظ، واشتقاق الاتجاه من `Locale`. | متوسطة |
| `CORE-23` | معرّف التطبيق قالب `com.example.*`، وإصدار Android موقّع بمفاتيح debug. | `android/app/build.gradle.kts:24, 37`؛ `project.pbxproj:385` | لا يمكن النشر في المتاجر، وتغيير المعرّف لاحقاً يفصل بيانات المثبّتين. | اعتماد معرّف نهائي ومفتاح توقيع قبل أي توزيع. | عالية |
| `CORE-24` | VIN يُكتب في السجل عبر `debugPrint`، وهو يعمل في بناء الإصدار أيضاً، ويظهر في سجل التطبيق. و`android:allowBackup` غير معطّل، فالافتراضي قد ينسخ التفضيلات، ومنها VIN والسجلات، احتياطياً. | `app_controller.dart:472-473, 544-545, 737`؛ `AndroidManifest.xml:41` | كشف بيانات تعريف المركبة عبر السجلات أو النسخ الاحتياطي. | حجب VIN في `log` كما يُحجب الموقع، وضبط قواعد النسخ الاحتياطي. | متوسطة |
| `CORE-25` | تقرير الفحص مع أقسام إضافية يفقد قسم «مواصفات المركبة»، لأن `extraSections` تُستبدل بدل أن تُضاف. | `app_controller.dart:1845` مع `1687` | قسم ناقص في PDF. | دمج القائمتين. | منخفضة |
| `CORE-26` | تجاهل تحديث درجة الصحة عند تبديل المركبة أثناء طلب جارٍ: الطلب الثاني يعود فوراً، ونتيجة الأول تُهمل. | `app_controller.dart:4997, 5004` | تبقى درجة المركبة الجديدة فارغة حتى تحديث لاحق. | إعادة الطلب في `finally` إن تغيّر المفتاح. | منخفضة |
| `CORE-27` | محتمل: قائمة الأكواد قد تُنسب للمركبة الخطأ إن بدّل المستخدم المركبة بين التحقق و`_applyScannedDtcs`، إذ توجد انتظارات بينهما بلا إعادة تحقق. | `app_controller_monitoring.dart:569-620`؛ `app_controller.dart:4013-4032` | نافذة قصيرة، وأثرها عرض أكواد المركبة السابقة حتى الفحص التالي. | إعادة التحقق من المعرّف قبل التطبيق مباشرة. | منخفضة |
| `CORE-28` | محتمل: ترحيل السجل المؤقت (`profile:` أو `adapter:`) إلى أول مركبة مسجّلة يُستعاد أو يُختار، دون تحقق من أنه يخصها. | `app_controller.dart:2436-2470` | اختلاط سجل سيارة غير مسجّلة بسجل أخرى. | سؤال المستخدم قبل الدمج، أو مقارنة الماركة وVIN. | متوسطة |

### الاتصال والتشخيص

| # | الوصف | الموقع | الأثر | الحل المقترح | الأولوية |
|---|---|---|---|---|---|
| `OBD-1` | إلغاء الفحص قبل الخطوة 12 على مركبة CAN: الحلقة تخرج قبل إسناد `midReply`، ثم يُستخدم `midReply!` فيُرمى خطأ null | `lib/services/diagnostic_scan_service.dart:485`، `:510` | تضيع كل النتائج الجزئية وتظهر رسالة فشل بدل «أُلغي الفحص» | إضافة خطوة `skipped` عندما يكون `midReply` فارغاً، واختبار للإلغاء | عالية |
| `OBD-2` | `_cancelled` يبقى true بعد الإلغاء، والخدمة نفسها تخدم القراءة الحية، فتعيد `readLiveValues` قيماً فارغة حتى الفحص الدوري التالي أو قراءة أخرى تصفّره | `diagnostic_scan_service.dart:75`، `:938`، `:966` | تتوقف القراءات الحية. إن دام ذلك 5 دورات (نحو 10 ثوانٍ على CAN) أُجلت القراءات السريعة 5 دقائق. وإن كان الفحص الدوري معطلاً فلا تعود حتى فحص أو قراءة أكواد جديدة | رمز إلغاء خاص بكل فحص بدل علم مشترك | عالية |
| `OBD-3` | `readDtcsQuick` تعيد `ok: true` إن نجح 03 وحده. فشل 07 أو 0A بمهلة أو انشغال يبدو كأن الأكواد المعلقة أو الدائمة اختفت | `diagnostic_scan_service.dart:765`–`:785`، `app_controller_monitoring.dart:519` | يُعلن العطل محلولاً ثم «جديداً» بعد دقيقة: تنبيهات وجلسات مكررة وسجل غير صحيح | إعادة الأوضاع التي نجحت فعلاً، والإبقاء على الحالة السابقة للوضع الفاشل | عالية |
| `OBD-4` | طلب 5 PIDs طوله 17 بايتاً، فيتسع لوسم من محرف واحد فقط. بعد الوسم 35 يُرسل بلا وسم، وعندها يقبل `_handleFrame` أي رد، حتى رداً متأخراً موسوماً بطلب سابق | `lib/ble_obd_service.dart:1484`، `:1522`، `:1597` | بعد مهلة منتهية قد يُنسب رد قديم إلى طلب حي جديد فتضيع قيم الدورة أو تتأخر | رفض الإطار الموسوم إن لم يُتوقع وسم، وتطبيق انتظار 600 ms على الطلبات بلا وسم، أو الاكتفاء بـ 4 PIDs | متوسطة |
| `OBD-5` | `_multiPidSupported` يُحسم من أول طلب مجمع ولا يُعاد تقييمه أبداً. مهلة عابرة واحدة تعطل التجميع حتى إغلاق التطبيق، وينتقل الحكم إلى مركبة أخرى | `diagnostic_scan_service.dart:44`، `:943` | عدد طلبات أكبر بنحو 5 مرات وقراءة أبطأ | عدم الحسم عند فشل الرد، وإعادة التعيين عند كل اتصال أو تغيير مركبة | متوسطة |
| `OBD-6` | `parsePid` يحذف `\n` قبل الفك فيلتصق آخر بايت من سطر بأول بايت من التالي. مثال محسوب: رد وحدتين على PID 30 بالقيمة 5 يُقرأ 48 | `lib/obd_protocol.dart:206`، `:283`؛ الاستدعاء `diagnostic_scan_service.dart:447` | قيم خاطئة بصمت للمسافة منذ المسح ودورات الإحماء عند رد أكثر من وحدة. العداد يتأثر فقط إن ردت وحدتان على `A6` | استخدام `decodeMultiPid` كما في `readOdometer` | متوسطة |
| `OBD-7` | القناع `FF` في UDS يعيد أيضاً أكواداً لم تفشل (مثل «لم يكتمل الاختبار»)، والتطبيق يضيفها كلها كأعطال `historical` بلا فحص أعلام الفشل | `diagnostic_scan_service.dart:549`–`:563` | احتمال ظهور أعطال غير موجودة وإرسالها للتحليل عند تفعيل الفحص المحسّن. الظهور الفعلي يعتمد على المركبة | تجاهل الكود إن لم يكن أي من البتات `01`، `02`، `04`، `08`، `20`، `80` مفعّلاً | متوسطة |
| `OBD-8` | كتابة `DTCCLR` في المنفذ اليدوي ترسل المسح مباشرة: بلا تأكيد، ولا فحص سرعة في التطبيق، ولا تسجيل حدث المسح. ينطبق غياب التأكيد على `RESET` و`OFF` أيضاً | `lib/controllers/app_controller.dart:3318`–`:3366` | مسح غير مقصود للأكواد وبيانات الجاهزية. يبقى حارس الحركة في الفيرموير فقط | توجيه `DTCCLR` إلى `clearFaultCodes` بعد تأكيد | متوسطة |
| `OBD-9` | المنفذ اليدوي يحذف المسافات والنقاط ويحوّل إلى أحرف كبيرة، فيُرسل `OBD 0100` على شكل `OBD0100`، وتتشوه قيم `APN=` و`SSID=` و`WPWD=` | `app_controller.dart:3335` | لا يمكن إرسال أوامر v2 يدوياً، وقد تُحفظ إعدادات شبكة خاطئة في الجهاز | الإبقاء على المسافات، وعدم تعديل ما بعد `=` | متوسطة |
| `OBD-10` | قراءات `once` تُطلب في الدورة 0 فقط. إن فشل الاكتشاف أو الطلب في تلك الدورة لا تُعاد حتى يُعاد بدء الجمع | `app_controller.dart:5428`، `:5444` | قد لا يُقرأ عداد ECU (`A6`) تلقائياً طوال الجلسة | تتبع ما قُرئ مرة بنجاح بدل رقم الدورة | متوسطة |
| `OBD-11` | رد `OK` على `DTCCLR` يعني أن الطلب وُضع في الانتظار، لا أن المسح نُفذ. التطبيق يفرغ الأكواد ويسجل المسح ويعلن نجاحه | `app_controller.dart:1574`–`:1598`، `lib/screens/diagnostic_scanner_screen.dart` (`_clear`) | إعلان نجاح غير مؤكد | عرض «أُرسل طلب المسح» ثم قراءة الأكواد تلقائياً للتحقق | متوسطة |
| `OBD-12` | المراقبة تبدأ دون معرفة VIN السيارة: `vinMismatch` يكون false ما دام `_vin` فارغاً، والفحص الدوري لا يقرأ VIN | `app_controller.dart:693`–`:699` | من ينقل الجهاز بين سيارتين قد تُسجل أعطال الثانية تحت الأولى حتى يُقرأ VIN | قراءة VIN صامتة بعد كل اتصال قبل بدء المراقبة | متوسطة |
| `OBD-13` | محاولة الإقلاع واحدة بمهلة 15 ثانية. إن فشلت لا تُجدول غيرها، ولا تنفع العودة إلى الواجهة لأن `_autoReconnectActive` يبقى false | `ble_obd_service.dart:773`–`:778`، `app_controller.dart:3724` | فتح التطبيق قبل تشغيل الجهاز يتطلب اتصالاً يدوياً | تفعيل المحاولات الخلفية بعد فشل محاولة الإقلاع | متوسطة |
| `OBD-14` | الفحص الأول على فيرموير v1 يحفظ رد الأمر `02`، وهو نسخة من أكواد 03، كأكواد إطار تجميد | `app_controller.dart:2859`، `:3017`، `:3043` | بيانات تشخيص غير صحيحة في السجل على v1 فقط | حذف الخطوة وتسجيلها غير مدعومة، كما في `readDtcFreezeFrame` | متوسطة |
| `OBD-15` | حد «قديمة» ثابت (12 ث) أقصر من دورة القراءات البطيئة (20 ث فأكثر على CAN)، ومساوٍ تقريباً للمتوسطة على غير CAN | `app_controller.dart:5322`، `:5440` | تظهر قراءات سليمة «قديمة» جزءاً من الوقت | حد يتناسب مع فئة القراءة وفترة الجمع | متوسطة |
| `OBD-16` | `DET?` لا يُحدَّث إلا أثناء الكشف أو عرض البطاقة. إن فُقد ECU ولم يصادف `STAT?` حالة `RUNNING` تبقى `ecuConnected` القديمة (محتمل، يعتمد على التوقيت) | `ble_obd_service.dart:977`، `protocol_detection.dart:648` | تُعرض «كُشف البروتوكول — جارٍ تأكيد التواصل» بدل «لا رد من وحدة التحكم» | طلب `DET?` عند كل انتقال إلى `noResponse` | منخفضة |
| `OBD-17` | `parseVin` يشترط 17 بايتاً متصلة بعد `49 02 01`، ولا يفك صيغة K-Line المقسمة إلى رسائل `49 02 01` حتى `49 02 05` | `lib/obd_protocol.dart:771` | يفشل `OBD 0902` على ISO 9141 وKWP. تبقى نسخة الجهاز المخزنة | تجميع الرسائل المرقمة | منخفضة |
| `OBD-18` | تفعيل `ATE1` يدوياً يجعل الصدى الموسوم يُقبل كرد، لأن تجاهل الصدى في فرع الطلبات بلا وسم فقط | `ble_obd_service.dart:1598`–`:1608` | تفشل الأوامر حتى إعادة الاتصال | تطبيق فحص الصدى على الفرعين | منخفضة |
| `OBD-19` | الإلغاء يُفحص داخل بعض الحلقات فقط، فتستمر خطوات 8–11 و15 | `diagnostic_scan_service.dart:366`–`:476`، `:610` | تأخر الإيقاف حتى 10 ثوانٍ لكل أمر لا يُرد عليه | فحص الإلغاء قبل كل خطوة | منخفضة |
| `OBD-20` | السجل يكتب كل الأوامر والردود عدا الإحداثيات، فيشمل VIN، وكلمة مرور Wi-Fi إن طُلبت يدوياً (`WPWD?`، `WPWD=`)، ويحفظها السجل المحلي أيضاً | `ble_obd_service.dart:1368`، `:1514`؛ `app_controller.dart:1148` | كشف بيانات حساسة عند مشاركة السجل | حجب قيم VIN وWPWD | منخفضة |
| `OBD-21` | مصنفان مختلفان للكود: `P0218` ناقل حركة في التنبيه ووقود في الفحص، و`P17xx` و`P27xx` ناقل حركة في `dtcSystemFor` ومحرك في `systemForCode` | `lib/services/dtc_classifier.dart:34`، `diagnostic_scan_service.dart:1164` | الكود نفسه تحت نظامين في شاشتين | قاعدة تصنيف واحدة | منخفضة |
| `OBD-22` | `flutter_blue_plus` يُستخدم بترخيص `License.nonprofit`، ورخصة الحزمة تشترط ترخيصاً تجارياً للاستخدام الربحي | `ble_obd_service.dart:804` | مخالفة محتملة إن نُشر التطبيق تجارياً | مراجعة الرخصة قبل النشر | متوسطة |

### الفيرموير

| # | الوصف | الموقع | الأثر | الحل المقترح | الأولوية |
|---|---|---|---|---|---|
| `FW-1` | BLE بلا اقتران أو تشفير أو مصادقة. أي جهاز في المدى يستطيع قراءة VIN والموقع وكلمة مرور Wi-Fi ‏(`WPWD?`) وإرسال `DTCCLR` و`RESET` و`PROTO=` | `ble_spp_server.c:166-189`، `telelogger.ino:2165` | كشف بيانات شخصية والتحكم بالجهاز | اقتران مع أذونات مشفّرة، وإلغاء رد `WPWD?` | حرجة |
| `FW-2` | يدخل الجهاز السكون بعد 180s دون سرعة ≥ 2 km/h حتى مع جلسة تطبيق نشطة أو محرك يعمل. بعدها ترد أوامر المركبة `ERR:NO_OBD`، وأي إيقاظ يعيد التشغيل ويقطع BLE | `telelogger.ino:1194-1211`، `:1553-1559` | انقطاع فحص في الورشة والمركبة واقفة | تحديث المؤقت عند وجود عميل BLE أو RPM > 0، وإيقاظ دون إعادة تشغيل | عالية |
| `FW-3` | `DTCCLR` يرد `OK` فور تسجيل الطلب. إن لم تكن ECU متصلة بقي الطلب معلّقاً (ما لم يُعَد تشغيل الجهاز) ونُفّذ عند أول اتصال لاحق دون إعادة فحص السرعة. ورد ECU على الوضع 04 مهمل دائماً | `telelogger.ino:1087-1091`، `:2329-2339`، `FreematicsOBD.cpp:160-165` | مسح متأخر غير متوقع، أو نجاح معلن دون مسح. ويعامل التطبيق `OK` كنجاح (`lib/controllers/app_controller.dart:1574-1597`) | رفض الطلب دون `OBD_READY`، وإعادة فحص السرعة عند التنفيذ، وإرجاع نتيجة `44` | عالية |
| `FW-4` | `03` و`DTCS?` و`DTC?` ترد `43 00` أو `DTC=0` حين لا توجد ECU أو قبل أول قراءة أو بعد فشلها، لأن الحالة لا تُفحص والمصفوفة تُصفَّر قبل القراءة | `telelogger.ino:1082-1086`، `:2292-2323` | "لا أعطال" كاذبة على المسار القديم | رد `ERR:NO_OBD` ووسم الزمن، والحفاظ على القيم عند الفشل | عالية |
| `FW-5` | رد التمرير محدود بـ 255 حرفاً. عند تجاوزه يُقطع دون علامة، وتبقى بقيته في UART فتُقرأ ردّاً على الأمر التالي | `telelogger.ino:1756-1764`، `FreematicsPlus.cpp:279` | فقد أكواد في ردود متعددة الوحدات | مخزن أكبر، تفريغ بعد القطع، وعلامة اقتطاع | متوسطة |
| `FW-6` | التمرير وUDS و`readDTC` لا تفرّغ UART قبل الإرسال، فرد متأخر بعد انتهاء المهلة قد يُنسب إلى الأمر التالي. والوسم يحمي إطارات BLE فقط | `telelogger.ino:1758-1759`، `:1861`، `FreematicsOBD.cpp:135` | قيمة خاطئة (محتمل، يعتمد على توقيت ECU) | استدعاء `flushInput()` قبل كل طلب | متوسطة |
| `FW-7` | `readDTC` تتخطى بايت العدد دائماً. ردود K-Line لا تحويه، فتُقرأ الأكواد مزاحة بايتاً (مثال: `43 01 08 01 09 00 00` تعطي `0801`). محتمل إن كان المعالج المساعد يوحّد الصيغة | `FreematicsOBD.cpp:139-151` | أكواد خاطئة على مركبات K-Line عبر `03` | تمييز الصيغة حسب `det.active` | متوسطة |
| `FW-8` | لا يُقرأ VIN ولا DTC عند اتصال ECU بعد الإقلاع، و`getVIN` لا تدعم صيغة K-Line | `telelogger.ino:1115-1118`، `FreematicsOBD.cpp:325` | `VIN` ترد `N/A` حتى إعادة الإقلاع. يعوّضها التطبيق بـ `0902` | استدعاء القراءة بعد كل اتصال | متوسطة |
| `FW-9` | عند امتلاء طابور BLE يُخرج الأمر الأقدم دون `free` ودون رد | `ble_spp_server.c:311-315` | تسريب ذاكرة وأوامر مفقودة بصمت | تحرير `temp` | متوسطة |
| `FW-10` | إن لم يُكشف حساس MEMS ينفّذ السكون `delay(-1)`، أي نحو 49.7 يوماً، دون خدمة BLE | `telelogger.ino:1544`، `:1064`، `dataserver.cpp:348-351` | جهاز صامت حتى فصل الطاقة | استخدام فحص الجهد بديلاً عند غياب الحساس | متوسطة |
| `FW-11` | مرشح القفزات في المكتبة يقارن بآخر موقع مقبول ولا يحدّثه عند الرفض. انتقال أكبر من 0.1 درجة دون تثبيت يوقف GNSS حتى إعادة الإقلاع | `FreematicsPlus.cpp:680-684`، `:696-700` | توقف المسار بعد انقطاع طويل | إعادة التهيئة بعد عدد من الرفض | متوسطة |
| `FW-12` | `LAT` و`LNG` ترجعان `0.000000` قبل التثبيت وآخر موقع بعد فقده، دون عمر | `FreematicsPlus.cpp:645`، `telelogger.ino:2280-2291` | موقع قديم يبدو حديثاً | إضافة أمر يعيد `gd->ts` أو حالة التثبيت | متوسطة |
| `FW-13` | سجل SD لا يكتب طابعاً زمنياً لكل مجموعة، لأن `timestamp()` تُستدعى في مسار الشبكة فقط | `telelogger.ino:1178`، `:1440` | سجل لا يمكن ترتيبه زمنياً دون GNSS | استدعاء `logger.timestamp()` | متوسطة |
| `FW-14` | `BATT` يستخدم المعامل 42 بينما تستخدم `STAT?` و`DET?` المعامل 45 على الدخل نفسه (فرق نحو 7%) | `telelogger.ino:2116`، `:299`، `:1128` | جهدان مختلفان للبطارية نفسها | توحيد المعامل بعد معايرة | متوسطة |
| `FW-15` | خيار `PROTOCOL_HTTPS_GET` لا يُترجم (`url` غير معرّف)، وWi-Fi في وضع HTTPS يستخدم اتصالاً دون TLS | `teleclient.cpp:551-562`، `FreematicsNetwork.h:98` | لا أثر في البناء الحالي، وخطر عند تغيير الإعداد | إصلاح الاسم واستخدام `WiFiClientSecure` | منخفضة |
| `FW-16` | `datalogger.ino` المعدّل محلياً فيه `else` بلا `if` ويستدعي `obd.sendCommand` غير الموجودة | `Freematics-master/firmware_v5/datalogger/datalogger.ino:676-689` | لا يُترجم. غير مستخدم في التطبيق | استعادة النسخة الأصلية | منخفضة |
| `FW-17` | `SSID=` و`WPWD=` و`APN=` لا تستدعي `nvs_commit` (محتمل) | `telelogger.ino:2135`، `:2163`، `:2169` | فقد الإعداد بعد إعادة التشغيل | إضافة `nvs_commit` | منخفضة |
| `FW-18` | الأمر المؤجل لا يُمسح عند انقطاع BLE فيُرسل رده إلى العميل التالي | `telelogger.ino:1660`، `ble_spp_server.c:365-370` | رد غريب في بداية الجلسة | مسحه عند الانقطاع | منخفضة |
| `FW-19` | `platform = espressif32` غير مثبّت الإصدار | `platformio.ini:12` | بناء غير قابل للتكرار | تثبيت `5.2.0` الموثقة | منخفضة |
| `FW-20` | رفع VIN والموقع وقراءات المركبة مفعّل افتراضياً إلى خادم المصنّع عبر UDP غير مشفّر عند وجود شريحة بيانات أو SSID محفوظ، ولا مفتاح لإيقافه | `telelogger.ino:2501`، `:1391-1405`، `teleclient.cpp:241-243`، `config.h:91-92` | خروج موقع المستخدم إلى طرف ثالث دون علمه | جعل الرفع اختيارياً ومعطّلاً افتراضياً، وأمر BLE لإيقافه | عالية |

### الرحلات والصيانة والصحة والتخزين

| # | الوصف | الموقع | الأثر | الحل المقترح | الأولوية |
|---|---|---|---|---|---|
| `DATA-1` | بنود خطة الصيانة تُرفع ولا تُستعاد. هاتف جديد يستورد قراءات العداد، فيصبح `odometerHistory` غير فارغ، فتُرسل بعد 5 ثوانٍ خطة `items: []` | `lib/controllers/app_controller.dart:4331`، `lib/controllers/app_controller.dart:4713` | `PUT` يستبدل البنود كاملة حسب `BACKEND_API_REQUIREMENTS.md:679`، فتضيع خطة المستخدم من الخادم أيضاً. هاتفان يطمس أحدهما خطة الآخر. الأثر على الخادم غير مختبر | استيراد `items` عند غياب خطة محلية قبل أي `PUT`، ثم `If-Match` بالإصدار | عالية |
| `DATA-2` | خيارا إخفاء VIN واسم المركبة لا يشملان «السجل المحفوظ»، وهو مفعّل افتراضياً في التقريرين الشامل والصحي. تُطبع جلسات الفحص بحقل `vin` وردودها الخام، والاسم والماركة والموديل | `lib/controllers/app_controller.dart:1693`، `lib/services/report_service.dart:1016`، `lib/models/vehicle_health.dart:869` | مستخدم فعّل الإخفاء يشارك تقريراً فيه رقم الهيكل كاملاً | تمرير الخيارات إلى بناء السجل وحذف الحقول الحساسة، مع اختبار يبحث عن VIN | عالية |
| `DATA-3` | `android:allowBackup` غير محدد ولا قواعد استثناء، فالقيمة الافتراضية للنظام مفعّلة | `android/app/src/main/AndroidManifest.xml` (وسم `<application>`) | ملفات المسارات وVIN وسجل المركبة قد تُنسخ إلى حساب المستخدم السحابي، خلاف ما تقوله الوثيقة | تعطيله أو استثناء `trip_routes` بقواعد نسخ؛ ومراجعة استثناء iCloud على iOS | عالية |
| `DATA-4` | بدء الرحلة وانتهاؤها يعتمدان على `rpm` وحده. `shouldAutoEnd` لا ينظر إلى السرعة | `lib/services/trip_recorder.dart:212`، `lib/services/trip_log_controller.dart:306` | سيارة هجينة تسير كهربائياً 60 ثانية تنتهي رحلتها وهي تتحرك، وتضيع المسافة حتى يعمل المحرك. السيارة الكهربائية لا تبدأ رحلة تلقائياً. التطبيق يقبل هذه الأنواع في الكتالوج | اعتبار السرعة > 0.5 مانعاً للإنهاء ومشغّلاً للبدء | عالية |
| `DATA-5` | سجل الصحة يعيد قائمة فارغة عند تلف JSON دون نسخة احتياطية، ثم تكتب أول عملية حفظ فوقه | `lib/data/local_health_repository.dart:71` | فقد صامت لجلسات الفحص أو الأكواد أو الصيانة، خلافاً لبقية المخازن. مثله `sensor_anomalies_v1` و`live_recordings_v1` و`inspection_history_v1` و`vehicle_specs_v1` | نسخة `.corrupt_backup` قبل أول كتابة وتحذير للمستخدم | عالية |
| `DATA-6` | كل دفعة قراءات تفك وتعيد ترميز حتى 4000 قراءة ثم تعيد تحليل الصحة كاملاً على خيط الواجهة، وAndroid يعيد كتابة ملف التفضيلات كله | `lib/data/local_health_repository.dart:394`، `lib/controllers/app_controller.dart:3086` | استهلاك معالج وبطارية أثناء القيادة يكبر مع السجل؛ احتمال تقطّع. الأحجام تقديرية | نقل القراءات إلى SQLite أو ملف إلحاقي، وفصل إعادة التحليل عن الكتابة | عالية |
| `DATA-7` | حد 4000 قراءة لكل الحساسات معاً. مع نحو 30 حساساً كل 30 ثانية يكفي أقل من ساعة ونصف قيادة | `lib/data/local_health_repository.dart:24`، `lib/controllers/app_controller.dart:5324` | قواعد الاتجاه تحتاج يومين من البيانات، فقد لا تعمل لمن يقود كثيراً. كذلك يعطي فحص بلا أكواد 100 للناقل والفرامل والهيكل (وزن 0.31) رغم أنها لا تُقرأ فعلاً، فيرتفع المجموع | حد لكل حساس أو تجميع يومي؛ وترجيح الوزن بالتغطية | متوسطة |
| `DATA-8` | الخادم يخصم الرحلة المحذوفة، والتطبيق يعيد إضافتها من سجله المحلي فقط | `lib/services/odometer_synchronization_service.dart:609` | هاتف جديد أو إعادة تثبيت يعرض عداداً أقل حتى أول قراءة مؤكدة | تعديل حساب الخادم ليطابق قرار المالك | متوسطة |
| `DATA-9` | محتمل: إعادة إرسال دفعة خط الأساس بعد مهلة تستخدم `collectionId` نفسه بمحتوى مختلف (`generatedAt` على الأقل) | `lib/services/baseline_collector.dart:552`، `lib/services/health_backend_api.dart:302` | إن كان الطلب الأول وصل، يرد الخادم `409 IDEMPOTENCY_KEY_REUSED` في كل محاولة، ولا مخرج إلا تجاهل النافذة | تثبيت الحمولة المختومة لإعادة الإرسال، أو معاملة 409 كنجاح | متوسطة |
| `DATA-10` | فشل `saveTrip` لا يمنع تنفيذ `clearInProgress` لأنهما مضافان معاً | `lib/services/trip_log_controller.dart:439` | إن فشلت الكتابة الأولى وحدها تُفقد الرحلة بعد إغلاق التطبيق. نادر | مسح اللقطة بعد نجاح الحفظ فقط، مع التحقق من معرّف الرحلة | متوسطة |
| `DATA-11` | التقرير الشامل يطبع كل حقل من كل سجل محفوظ كسطر مستقل، حتى 4000 قراءة و100 جلسة، ويُبنى على خيط الواجهة | `lib/controllers/app_controller.dart:1709`، `lib/services/report_service.dart:1016` | محتمل: مئات الصفحات وتجمّد أو نفاد ذاكرة مع سجل ممتلئ. لا اختبار بهذا الحجم | ملخص محدود للقراءات وبناء في `Isolate` | متوسطة |
| `DATA-12` | حذف سجل الصحة يحذف مفاتيح الصحة فقط. لا دالة في التطبيق تحذف الرحلات والمسارات والعداد والخطة وخط الأساس والتسجيلات لمركبة معاً. `MaintenancePlanStore.clearVehicle` بلا مستدعٍ | `lib/controllers/app_controller.dart:3296`، `lib/data/maintenance_plan_store.dart:134` | بيانات مركبة قديمة تبقى على الهاتف؛ أثر على الخصوصية والحجم | خدمة حذف واحدة تمر على كل المخازن | متوسطة |
| `DATA-13` | التسجيل الحي يُحفظ مرتين كاملاً: في مفتاحه وفي صندوق الإرسال، والصندوق يُعاد ترميزه كله بعد كل عنصر | `lib/controllers/app_controller.dart:5765`، `lib/data/pending_submission_queue.dart:366` | إن لم يكن المسار منشوراً تتراكم التسجيلات في مفتاح واحد قد يبلغ عدة ميجابايت | حفظ معرّف فقط في الصندوق وقراءة المحتوى عند الإرسال | متوسطة |
| `DATA-14` | رحلات سجل العداد غير المشمولة بقراءة مرجعية لا تُقص | `lib/models/odometer_ledger.dart:309` | مركبة لا يُدخل لها عداد يكبر سجلها بلا حد، ويُعاد كتابته كل مرة | دمج الرحلات القديمة في مجموع مرجعي | منخفضة |
| `DATA-15` | شفرة بلا استخدام: `setAutoRecord`، `TripRouteTrackingService.setEnabled`، فرع `TripCompleteness.partial`، `PendingSubmissionKind.baseline` لا يُضاف أبداً | `lib/services/trip_log_controller.dart:234`، `lib/controllers/app_controller.dart:4905` | التباس للمطور الجديد | إزالتها أو توثيقها كتوافق قديم | منخفضة |

### الذكاء الاصطناعي

| # | الوصف | الموقع | الأثر | الحل المقترح | الأولوية |
|---|---|---|---|---|---|
| `AI-1` | يُرسل للتحليل كل الأكواد (مخزّنة + معلّقة + دائمة)، بينما تُحفظ في `dtcCodes` المخزّنة وحدها. الإلحاق يشترط تطابق المجموعتين تماماً، فيُهمل بصمت | `lib/controllers/app_controller.dart:2106-2124`؛ المستدعون `:4047/4071` و`:4175/4218` و`lib/controllers/app_controller_monitoring.dart:630/668` | فحص فيه كود معلّق أو دائم غير مخزّن يُحفظ بلا تحليل؛ يغيب الشرح والخطورة عن السجل وفلتر الخطورة وحمولة التحليل متعدد الجلسات | المطابقة بـ `scanId` والمركبة، أو مقارنة اتحاد الأكواد الثلاثة | عالية |
| `AI-2` | تبويب المساعد يبقى حياً في `IndexedStack` ولا يستدعي `_refresh` إلا مرة. بعد تبديل المركبة يمسح `setVehicle` القوائم ولا يعيد أحد تحميلها | `lib/screens/vehicle_assistant_screen.dart:124-129`، `lib/services/vehicle_assistant_controller.dart:219` | تظهر «لا توجد محادثات بعد» وبلا اقتراحات للمركبة الجديدة حتى السحب للتحديث؛ وكذلك عند زيارة التبويب قبل اختيار مركبة | إعادة التحميل عند تغيّر `assistant.vehicleId` | عالية |
| `AI-3` | `startNewConversation` و`setVehicle` يزيدان الحقبة ولا يصفّران `_messagesLoading`، وكتلة `finally` تتجاهل التصفير لأن الحقبة تغيّرت. السيناريو: فتح محادثة على خادم بطيء ثم الضغط على «محادثة جديدة» | `lib/services/vehicle_assistant_controller.dart:458` و`:511`؛ وينطبق على `_conversationsLoading` عند `:332` | هيكل تحميل دائم بدل الحالة الفارغة والاقتراحات حتى إرسال رسالة، ومنع تحميل الرسائل الأقدم | تصفير مؤشرات التحميل عند زيادة الحقبة | متوسطة |
| `AI-4` | `refreshRemoteHealthScore` يعود فوراً إن كان طلب جارياً حتى لو كان لمركبة سابقة، والطلب القديم يُهمل نتيجته. كما تُكتب أخطاء المركبة القديمة بلا تحقق | `lib/controllers/app_controller.dart:4997`، `:5016-5021` | تبديل سريع للمركبة يترك الجديدة بلا درجة، أو بخطأ يخص غيرها | ربط المؤشر بالمركبة وإعادة الجلب عند اختلافها | متوسطة |
| `AI-5` | **حُلّ 2026-12-17.** كان: عنوان `/api/analyze/dtc` ثابت ولا يتبع `HEALTH_API_BASE_URL`، وتُنشأ الخدمة بلا تمرير عنوان | `lib/services/dtc_analysis_service.dart:74`، `lib/controllers/app_controller.dart:116`، `lib/screens/vehicle_diagnostic_history_screen.dart:372` | بناء تجريبي موجّه لخادم آخر يظل يرسل الأكواد ومعرّف المركبة إلى خادم الإنتاج | اشتقاق العنوان من `HealthApiConfig` | متوسطة |
| `AI-6` | الاختيار نفسه يعيد `requestId` نفسه مع جسم قد يتغيّر (ملاحظات الجلسة، وصول تحليل، دورة حياة الأكواد). العقد الموثّق يعيد `409 IDEMPOTENCY_KEY_REUSED` لجسم مختلف، والنتيجة الأصلية لجسم مطابق | `lib/controllers/app_controller.dart:5118-5122`، `BACKEND_API_REQUIREMENTS.md:154` | رفض الإرسال بعد تعديل ملاحظة، وتعذّر إعادة تحليل الاختيار نفسه بعد فشل نهائي. الأثر محتمل لأن الخادم غير متحقق منه | اشتقاق المعرّف من بصمة الحمولة، ومعرّف جديد بعد الفشل | متوسطة |
| `AI-7` | إلغاء إعادة التوليد يمر بـ `_markCancelled` دون استعادة الرد السابق (الاستعادة عند الفشل فقط) | `lib/services/vehicle_assistant_controller.dart:949-951` و`:1294` | يختفي الرد القديم ويحل محله «أُلغي الطلب» إلى أن يُعاد فتح المحادثة | تمرير `restoreOnFailure` إلى مسار الإلغاء | متوسطة |
| `AI-8` | `_multiAnalysisRunning` عام لا يخص مركبة، ومسارا الخطأ وتحديث النص يكتبان بلا تحقق من المركبة | `lib/controllers/app_controller.dart:5111`، `:5151`، `:5173-5183` | بعد تبديل المركبة يُمنع تحليل الجديدة حتى 3 دقائق وقد يظهر لها خطأ السابقة | إلغاء المتابعة عند التبديل والتحقق قبل الكتابة | متوسطة |
| `AI-9` | `evaluateRemoteHealthScore` يضع الدرجة الجديدة ثم يستدعي التحديث الذي يقرأ `previous` منها، فيقارن الدرجة بنفسها | `lib/controllers/app_controller.dart:5039-5042` و`:5001-5015` | تنبيه «انخفاض درجة الصحة» لا يصدر بعد فحص جديد، وهو وقته الأساسي | المقارنة قبل الإسناد في `evaluateRemoteHealthScore` | متوسطة |
| `AI-10` | أول 400/422 تنجح بعده إعادة الأكواد يوقف إرسال السياق حتى إغلاق التطبيق، حتى لو كان سببه قيمة واحدة في فحص واحد | `lib/services/dtc_analysis_service.dart:188-194` | تحليلات لاحقة بلا مركبة ولا أدلة ولا ربط بـ `vehicleId`، دون إشعار | تصفير المؤشر بعد مدة أو ربطه ببصمة الحمولة | متوسطة |
| `AI-11` | أربعة محللات خطورة بمفردات مختلفة: `faultSeverityOf` لا يعرف «مرتفع/مرتفعة»، و`_severityOf` لا يعرف `severe` و«خطير» | `lib/models/fault_insight.dart:26`، `lib/screens/ai_analysis_screen.dart:86`، `lib/models/ai_assistant.dart:174`، `lib/controllers/app_controller.dart:3957` | نص خطورة عربي قد يظهر بمستوى مختلف بين شاشتين | دالة واحدة مشتركة | منخفضة |
| `AI-12` | زر «تحليل السجل بالذكاء الاصطناعي» ظاهر دائماً ويفشل دائماً | `lib/screens/vehicle_diagnostic_history_screen.dart:255` و`:644` | تجربة مضللة | إخفاؤه أو تعطيله ما دامت الخدمة غير مربوطة | متوسطة |
| `AI-13` | محتمل: الاقتراح يُطلب عند اختيار المركبة، غالباً قبل معرفة الحساسات المدعومة، بمفتاح ثابت `sensor-reference:<vehicleId>` مع جسم قد يتغيّر | `lib/controllers/app_controller_monitoring.dart:486` و`:896`، `lib/services/health_backend_api.dart:675` | طلب بقائمة حساسات فارغة، أو 409 لاحقاً | الطلب بعد اكتشاف الحساسات ومفتاح من الجسم | منخفضة |
| `AI-14` | **حُلّ في التطبيق 2026-12-17** (`SessionHttpClient`)، ويبقى الخادم. كان: لا يُمرَّر `bearerToken` إلى `HealthBackendApi` في أي موضع، و`DtcAnalysisService` لا يدعمه أصلاً | `lib/controllers/app_controller.dart:302-303` | كل واجهات الذكاء الاصطناعي بلا هوية مستخدم؛ محادثات وسجل مركبة يعتمد عزلها على سرية المعرّف فقط متى نُشرت | تسجيل دخول وتحقق ملكية على الخادم قبل الإطلاق العام | حرجة |
| `AI-15` | حقل البحث في المحادثات يغيّر `searchQuery` عند الكتابة دون تصفية، ولا يرسل إلا عند تأكيد لوحة المفاتيح؛ وطلبا بحث متزامنان قد تصل نتيجتهما معكوسة | `lib/screens/vehicle_assistant_screen.dart:438-439`، `lib/services/vehicle_assistant_controller.dart:297-318` | قائمة لا تطابق النص المكتوب | تأخير قصير ثم طلب، ورقم تسلسل للنتائج | منخفضة |
| `AI-16` | فشل إكمال الشروحات أثناء PDF يضبط `_dtcAnalysisError` مع بقاء التحليل، وشاشة التفاصيل تعرض الخطأ قبل النظر في التحليل الموجود | `lib/controllers/app_controller.dart:1795`، `lib/screens/fault_details_screen.dart:253` | إخفاء الشرح الكامل لكود ناجح بعد محاولة PDF بلا شبكة | عرض التحليل إن وُجد ثم الخطأ | منخفضة |
| `AI-17` | `_HeaderCard` يستقبل `fault` للأكواد المكتشفة فقط، فلا تظهر خطورة الكود اليدوي وثقته في الترويسة خلافاً لتعليق الكود | `lib/screens/fault_details_screen.dart:136` و`:170` | نقص عرض؛ البطاقة تحتها تعرض الخطورة | تمرير `fault ?? _fault` | منخفضة |
| `AI-18` | تحليل سجل بعيد و PDF له ينشئان `DtcAnalysisService()` جديدة بلا سياق، وبالأكواد المخزّنة فقط في حالة التحليل | `lib/screens/vehicle_diagnostic_history_screen.dart:354-372` و`:429` | تحليل عام لا يعرف المركبة ولا الحالة، ويتجاهل المعلّق والدائم | استعمال خدمة المتحكم مع سياق من السجل | متوسطة |
| `AI-19` | كل فحص سليم يرسل طلباً بقائمة أكواد فارغة لجلب عنوان «لا أعطال» | `lib/controllers/app_controller.dart:1480`، `lib/services/dtc_analysis_service.dart:172-176` | طلب شبكة لا يلزم، وبطاقة خطأ تحليل بجوار نتيجة سليمة عند انقطاع الشبكة | الاكتفاء بالنص المحلي عند غياب الأكواد | منخفضة |
| `AI-20` | `language` لا تُمرَّر إلى سياق الأكواد ولا إلى التحليل متعدد الجلسات، ولا تدخل في البصمة | `lib/controllers/app_controller.dart:1948` و`:5088` | بلا أثر اليوم لأن اللغة مثبتة على العربية؛ سيظهر الخلل عند إضافة الإنجليزية | تمرير لغة الواجهة وإضافتها للبصمة | منخفضة |

### الخادم والمزامنة

| # | الوصف | الموقع (file:line) | الأثر | الحل المقترح | الأولوية |
|---|---|---|---|---|---|
| `BE-1` | **الخادم يرفض كل طلب بلا حساب منذ 2026-12-17 (فُحص بالقراءة). يبقى تجربة العزل بين حسابين.** كان: لا مصادقة ولا ملكية في أي طلب بلا حساب، والبحث يعيد مركبات بـ VIN من حرف واحد | `lib/services/vehicle_management_api.dart:91`، `lib/controllers/app_controller.dart:303`، `lib/screens/home_screen.dart:401` | أي شخص يستطيع قراءة سجل مركبة غيره والكتابة فيه ما دام الخادم لا يطبق الملكية | حسابات ورمز قصير العمر يُحقن في العملاء الأربعة، وتحقق ملكية على الخادم قبل الإطلاق | حرجة |
| `BE-2` | **حُلّ 2026-12-17.** كان: `HEALTH_API_BASE_URL` يغيّر عميلين فقط من أربعة | `lib/services/vehicle_management_api.dart:80`، `lib/services/dtc_analysis_service.dart:74` | بناء تجريبي يسجّل المركبة على خادم الإنتاج ويرسل صحتها إلى خادم آخر لا يعرف معرّفها | مصدر إعداد واحد للعنوان | عالية |
| `BE-3` | **مُنع لسيارات الأسطول 2026-12-17، ويبقى للسيارات الشخصية.** إرسال خطة صيانة ببنود فارغة من هاتف جديد: القراءة المجلوبة للعداد تجعل السجل غير فارغ، فيُرسل PUT كامل بـ `items: []`، والبنود لا تُستورد أبداً | `lib/controllers/app_controller.dart:4326`، `:4713`، `lib/services/maintenance_center_controller.dart:534` | محو خطة الهاتف الأول من الخادم إن طبّق الاستبدال الكامل الموثق (N9). الإرسال مؤكد في الكود، والمحو محتمل | استيراد `items` قبل أول إرسال، أو عدم إرسال البنود إن لم تُحمَّل من الخادم، مع `If-Match` | عالية |
| `BE-4` | عند تجاوز 300 يُحذف الأقدم من أي نوع، و`notificationState` يضيف عنصراً جديداً مع كل قراءة | `lib/data/pending_submission_queue.dart:469`، `lib/controllers/app_controller_monitoring.dart:765` | مع خادم لم ينشر الإشعارات تتراكم عناصر ثانوية وتطرد رحلات وجلسات فحص لا يعاد إدراجها | معرّف ثابت لحالات التنبيهات يُدمج، وحذف الأنواع الثانوية أولاً | عالية |
| `BE-5` | رد 404 ليس JSON (صفحة HTML) على المواصفات يرمي `FormatException` قبل فحص رمز الحالة، فيُصنَّف «شبكة» | `lib/services/vehicle_management_api.dart:261`، `lib/controllers/app_controller.dart:606` | تتوقف دورة الإرسال كلها عند هذا العنصر بدل تأجيله 24 ساعة، ويتكرر ذلك مع كل محاولة | فحص `statusCode` أولاً وتمريره عند فشل فك الترميز | متوسطة |
| `BE-6` | `_lastNotificationSync` واحد لكل المركبات ويُحسب بساعة الهاتف بعد الرد | `lib/controllers/app_controller.dart:4949`، `:4959` | بعد التبديل إلى مركبة ثانية لا تصل تنبيهاتها السابقة حتى إعادة تشغيل التطبيق، وساعة متقدمة تُسقط تنبيهات | مؤشر لكل مركبة من أكبر وقت أعاده الخادم | متوسطة |
| `BE-7` | VIN كامل في السجلات: عند الاختيار والتسجيل، وضمن رابط NHTSA في نص الاستثناء | `lib/controllers/app_controller.dart:473`، `:545`، `lib/services/vin_decoder.dart:393` | يظهر في سجل النظام وفي سجل قابل للنسخ والمشاركة | إخفاء كل VIN عدا آخر 4، وتعطيل `debugPrint` في الإصدار | متوسطة |
| `BE-8` | نص الاستثناء التقني، وفيه رابط الطلب ومعرّف المركبة، يُدمج في الرسالة المعروضة | `lib/services/health_backend_api.dart:1639`، `lib/data/remote_health_repository.dart:123` | كشف عنوان الخادم والمعرّفات للمستخدم وفي `lastError` المحفوظ | رسالة ثابتة للعرض والتفاصيل في سجل منقّح | منخفضة |
| `BE-9` | حذف سجل الصحة لا يمس الخادم ولا عناصر `scan` المعلّقة للمركبة | `lib/controllers/app_controller.dart:3296`، `lib/data/remote_health_repository.dart:510` | جلسة حذفها المستخدم قد تُرفع بعد الحذف، ولا وسيلة لمحو بيانات الخادم | إلغاء عناصر المركبة من الصندوق، وخيار حذف من الخادم بعد المصادقة | عالية |
| `BE-10` | شاشة السجل البعيد تقرأ الملف وسجل الصيانة والأكواد والحساسات، والتطبيق لا يرسلها إلى تلك المسارات | `lib/screens/vehicle_health_record_screen.dart:43` إلى `:48` | أقسام فارغة رغم وجود بيانات محلية، إلا إن اشتقها الخادم من الجلسات | مزامنة السجلات أو عرض المحلي مع توضيح المصدر | متوسطة |
| `BE-11` | نجاح `scan` عبر الصندوق لا يطلب تقييم الدرجة ولا يعلّم الجلسة مؤكدة | `lib/controllers/app_controller.dart:4920` مقارنة بـ `:2261` | جلسات المراقبة التلقائية لا تحدّث درجة الخادم، والمساعد يعاملها كغير مرفوعة | تنفيذ الخطوتين بعد نجاح الإرسال | متوسطة |
| `BE-12` | `saveScanConfirmed` لا يحوّل المهلة وانقطاع الشبكة إلى `HealthRepositoryException` | `lib/data/remote_health_repository.dart:290`، `lib/data/pending_submission_queue.dart:621` | الصندوق لا يوقف الدورة، فتنتظر كل جلسة معلّقة 30 ث بلا فائدة وتُحفظ رسالة تقنية | المرور عبر `_request` نفسه | متوسطة |
| `BE-13` | إضافة عنصر أثناء دورة إرسال لا تطلق دورة بعدها | `lib/controllers/app_controller.dart:4832` | يتأخر العنصر، كحذف رحلة، حتى 5 دقائق | علم «أعد التشغيل» بعد انتهاء الدورة | منخفضة |
| `BE-14` | «مزامنة الآن» يتجاهل العناصر المؤجلة | `lib/screens/sync_status_screen.dart:46`، `lib/data/pending_submission_queue.dart:536` | بعد نشر نقطة جديدة قد ينتظر المستخدم حتى 24 ساعة بلا وسيلة للتعجيل | خيار إجبار يتجاهل `nextAttemptAt` | منخفضة |
| `BE-15` | إلزام HTTPS في المساعد وتنزيل الصور فقط | `lib/services/health_backend_api.dart:1187`، `:1508` | بناء بعنوان `http://` يرسل VIN بلا تشفير على منصة تسمح به | نقل الفحص إلى نواة كل العملاء مع استثناء صريح للتطوير | منخفضة |
| `BE-16` | طلب النطاقات المقترحة يُرسل عند اختيار المركبة، وقد يسبق اكتشاف PIDs، وتُحفظ النتيجة 30 يوماً | `lib/controllers/app_controller_monitoring.dart:900` | اقتراح مبني على قائمة حساسات فارغة يبقى شهراً | تأجيل الطلب حتى تُعرف `_liveSupportedPids` | منخفضة |
| `BE-17` | وقت آخر فحص للصورة يُسجَّل قبل نجاح الطلب، ومثله فاصل العداد | `lib/services/vehicle_image_repository.dart:338`، `lib/controllers/app_controller.dart:4707` | فشل عابر يؤخر المحاولة التالية 6 ساعات أو 15 دقيقة | تسجيل الوقت بعد النجاح | منخفضة |
| `BE-18` | الواجهة تقول «متزامنة مع حسابك» ولا حساب في التطبيق | `lib/models/vehicle_image.dart:29` | توقع خصوصية غير موجودة لصورة على خادم بلا ملكية | «محفوظة على الخادم» | منخفضة |
| `BE-19` | لا تعطيل للنسخ الاحتياطي في Android | `android/app/src/main/AndroidManifest.xml:41` | مسارات GPS وVIN وحمولات الصندوق تدخل النسخ الاحتياطي للحساب | `allowBackup="false"` أو قواعد استثناء للملفات الحساسة | متوسطة |
| `BE-20` | بناء الإصدار موقّع بمفتاح التصحيح، والمعرّف `com.example.obd3_scanner` | `android/app/build.gradle.kts:24`، `:37` | لا يصلح للنشر، ولا يثبت هوية الناشر | مفتاح ومعرّف خاصان خارج المستودع | عالية |

### الشاشات: الرئيسية والتشخيص والمراقبة

نسب التباين محسوبة من قيم `lib/theme/app_colors.dart` بصيغة WCAG.

| # | الوصف | الموقع | الأثر | الحل المقترح | الأولوية |
|---|---|---|---|---|---|
| `UIA-1` | السحب للتحديث في الرئيسية يستدعي `controller.scan` بلا تحقق من الاتصال. `BleObdService.scan` يضع الحالة `scanning` ثم `disconnected` عند انتهاء البحث، ولا مسار يعيدها إلى `connected` لأن رابط BLE لم ينقطع فعلاً. | `lib/screens/home_screen.dart:286`، `lib/controllers/app_controller.dart:1034`، `lib/ble_obd_service.dart:608`، `lib/ble_obd_service.dart:659` | سحب القائمة والجهاز متصل يوقف البيانات الحية، ويرسل تنبيه انقطاع غير متوقع، ويعرض «غير متصل» حتى يعيد المستخدم الاتصال. زر البحث في إدارة الجهاز معطّل عند الاتصال لهذا السبب. | منع `scan()` داخل الخدمة عند الاتصال، وجعل سحب الرئيسية يحدّث البيانات (`loadHealthData`، الصيانة) | حرجة |
| `UIA-2` | في تبويب الأعطال، `readDtcFreezeFrame` و`clearFaultCodes` يرفعان `busy`، فتستبدل الشاشة جسمها بهيكل التحميل ويُزال القسم الذي بدأ العملية. عند انتهائها تكون `context.mounted` = false فتعود الدالة قبل `showResultSheet`. | `lib/screens/faults_screen.dart:94`، `lib/screens/faults_screen.dart:646`، `lib/screens/faults_screen.dart:838`، `lib/controllers/app_controller.dart:1132` | بعد مسح الأكواد أو قراءة إطار التجميد لا تظهر ورقة النتيجة ولا النصيحة بإعادة الفحص. الفشل يظهر فقط في لافتة الخطأ العامة. | الاحتفاظ بالأقسام أثناء الانشغال، أو عرض النتيجة من سياق الشاشة الأب | عالية **انتهت (2026-12-17): أُزيل المسار من شاشة الأعطال، وبقي مسار الفحص الشامل.** |
| `UIA-3` | أسهم «عرض المزيد» و«البيانات الحية» تختار `chevron_left` في RTL، لكن أيقونات chevron في Flutter المستخدم تنعكس تلقائياً (`matchTextDirection: true`)، فتنعكس مرتين وتشير إلى اليمين. الأمر نفسه لـ `chevron_left_rounded` المكتوب مباشرة. | `lib/screens/home_widgets/home_quick_tools.dart:211`، `lib/screens/home_widgets/vehicle_overview_carousel.dart:595`، `lib/screens/home_widgets/vehicle_overview_carousel.dart:1000`، `lib/screens/notifications_screen.dart:534`، `lib/screens/notifications_screen.dart:1566`، `lib/screens/monitoring_settings_screen.dart:167`، `lib/screens/settings_screen.dart:73` | السهم يشير عكس اتجاه التقدّم في العربية، بينما بقية الصفوف التي تستخدم `chevron_right` صحيحة | استخدام `Icons.chevron_right_rounded` دائماً دون شرط | متوسطة |
| `UIA-4` | عدد «مخزّنة» في ملخص المركبة = كل الأكواد ناقص المعلّقة. الكود المخزّن والمعلّق معاً (حالة شائعة: 03 و07) يُطرح من المخزّن، والكود الدائم فقط يُحسب مخزّناً. | `lib/screens/home_widgets/vehicle_overview.dart:49` | P0301 مخزّن ومعلّق يظهر «0 مخزّنة • 1 معلّقة» فيبدو العطل غير مؤكد | العدّ من `scannedDtcs` حسب الحالة مباشرة | متوسطة |
| `UIA-5` | ألوان دلالية بنسخة الوضع الفاتح تُستخدم نصاً في الوضع الداكن بدل `Palette`: ‏`AppColors.error` ‏3.39:1 و`warning` ‏3.47:1 و`info` ‏3.21:1 و`success` ‏3.52:1 على البطاقة الداكنة، وأقل داخل الشارات الملوّنة (حتى 2.95:1). | `lib/screens/notifications_screen.dart:21`، `lib/screens/notifications_screen.dart:662`، `lib/screens/notifications_screen.dart:1362`، `lib/screens/live_data_screen.dart:627`، `lib/screens/live_data_screen.dart:633`، `lib/screens/live_data_screen.dart:2460`، `lib/screens/diagnostic_scanner_screen.dart:1788`، `lib/screens/diagnostic_scanner_screen.dart:1884`، `lib/screens/vehicle_connection_card.dart:483`، `lib/screens/monitoring_settings_screen.dart:512`، `lib/screens/vehicle_image_editor.dart:383`، `lib/screens/home_screen.dart:471` | خطورة التنبيه وشارتا «قديمة» و«خارج المجال» ورسائل الخطأ بخط 11–12 أقل من 4.5:1، خلافاً لما تعد به `DESIGN_SYSTEM.md` | استخدام `palette.error` و`palette.warning` أو `palette.readable(...)` | متوسطة |
| `UIA-6` | بعد مسح الأكواد يضبط المتحكم `hasReadDtc = true` بقائمة فارغة، فتعرض الشاشة «نتيجة الفحص الفعلي (وقت) تُبيّن أن نظام المركبة لا يحتفظ بأكواد» بوقت القراءة **السابقة** للمسح، دون قراءة جديدة. | `lib/screens/faults_screen.dart:173`، `lib/controllers/app_controller.dart:1591` | ادعاء سلامة غير مقروء، وبوقت قراءة كانت فيها أكواد | حالة «مُسحت الأكواد، أعد الفحص للتأكد» بالاعتماد على وقت المسح | عالية |
| `UIA-7` | حوار «حذف كل التنبيهات» يقول «ستُحذف التنبيهات المعروضة»، لكن `clearAll` يتجاهل تصفية الخطورة والفئة والتاريخ ويحذف كل تنبيهات المركبة المختارة. | `lib/screens/notifications_screen.dart:231`، `lib/screens/notifications_screen.dart:247`، `lib/services/notification_center.dart:639` | فقدان تنبيهات لم يرَها المستخدم، بلا تراجع | حذف المعروض فقط أو تصحيح النص. إضافة «تراجع» للحذف بالسحب | متوسطة |
| `UIA-8` | ترويسة تفاصيل العطل تستلم تحليل الأكواد المكتشفة فقط؛ تحليل الكود خارج آخر فحص (`_fault`) لا يُمرَّر. | `lib/screens/fault_details_screen.dart:135`، `lib/screens/fault_details_screen.dart:170` | لا خطورة ولا اسم ولا ثقة في الترويسة عند الفتح من تنبيه أو مساعد لكود ليس في آخر فحص | تمرير `detected ? fault : _fault` | منخفضة |
| `UIA-9` | ورقة اختيار المركبة لا تعرض المركبات المسجّلة قبل الكتابة، وتعرض نص الاستثناء الخام عند الخطأ بلا إعادة محاولة. | `lib/screens/home_screen.dart:470`، `lib/screens/home_screen.dart:473` | تبديل المركبة يتطلب تذكّر الاسم أو رقم الهيكل | عرض آخر المركبات أو القائمة كاملة، واستخدام `ErrorBanner` مع `onRetry` | متوسطة |
| `UIA-10` | **أُصلحت في 2026-12-16** مع تخصيص الألوان. الأصل: أيقونة إطار التجميد بلون `AppColors.olive` ثابت (#222831) على بطاقة داكنة #161B22: تباين 1.17:1. | `lib/screens/faults_screen.dart:693` | الأيقونة شبه مخفية في الوضع الداكن | `palette.onPrimary` | منخفضة |
| `UIA-11` | شاشة البيانات الحية تعيد كل ثانية بناء كل بطاقات الحساسات (عمود غير مؤجل داخل `ListView`) وتعيد فهرسة كل القراءات المحفوظة (حتى 4000) في `_HistoryIndex`. | `lib/screens/live_data_screen.dart:107`، `lib/screens/live_data_screen.dart:251`، `lib/screens/live_data_screen.dart:1530`، `lib/controllers/app_controller.dart:3097` | استهلاك معالج وبطارية مع عشرات الحساسات؛ الأثر الفعلي غير مقيس | `ListView.builder`، وحساب الفهرس عند تغيّر `healthReadings` فقط، وحصر المؤقّت في نصوص الوقت | متوسطة |
| `UIA-12` | رقم هيكل أمريكا الشمالية يُرسل إلى خدمة NHTSA فور اكتمال 17 محرفاً بلا موافقة مسبقة؛ نص التوضيح يظهر فقط قبل اكتمال البحث. | `lib/screens/home_screen.dart:626`، `lib/screens/home_screen.dart:1194` | مشاركة معرّف المركبة مع طرف ثالث دون علم واضح | إظهار الإفصاح قبل الإرسال أو جعل البحث بطلب المستخدم | متوسطة |
| `UIA-13` | سحب ورقة إضافة المركبة أو الضغط خارجها يغلقها دون تأكيد، حتى أثناء الحفظ، رغم تعطيل زري الرجوع والإغلاق. | `lib/screens/home_screen.dart:247` | فقدان نموذج من 9 خطوات، أو إغلاق قبل معرفة نتيجة الحفظ | `PopScope` وتأكيد عند وجود إدخال | منخفضة |
| `UIA-14` | شاشة القص تنتج 16:9 وتقول «هكذا ستظهر في بطاقة المركبة»، بينما البطاقة 3:2 بملء `BoxFit.cover`، فيُقص نحو 8% إضافية من كل جانب. | `lib/screens/vehicle_image_editor.dart:322`، `lib/services/vehicle_image_processing.dart:72`، `lib/screens/home_widgets/vehicle_card.dart:349` | المعاينة لا تطابق النتيجة، وقد تُقص مقدمة السيارة | معاينة داخل إطار 3:2، أو توحيد النسبة مع مراعاة الصور المحفوظة والخادم | منخفضة |
| `UIA-15` | تفاصيل الجلسة البعيدة تعرض أسماء حقول JSON وخرائط Dart الخام ووقتاً بصيغة ISO، وبطاقة السجل تعرض `mode` و`status` الخامين. | `lib/screens/vehicle_diagnostic_history_screen.dart:531`، `lib/screens/vehicle_diagnostic_history_screen.dart:545`، `lib/screens/vehicle_diagnostic_history_screen.dart:207` | شاشة غير مفهومة للمستخدم العادي وغير متسقة مع بقية التطبيق | تسميات عربية و`formatRecordTime`، ونقل الخام إلى قسم تقني مطوي | متوسطة |
| `UIA-16` | `FutureBuilder` في مربع الخلفية ينشئ `isIgnoringBatteryOptimizations()` داخل `build`، والشاشة تُبنى مع كل إشعار من المتحكم. | `lib/screens/monitoring_settings_screen.dart:296` | استدعاء متكرر لقناة المنصة أثناء الجمع الحي | حفظ الـ `Future` في حالة ويدجت وتحديثه عند العودة من الإعدادات | منخفضة |
| `UIA-17` | الترجمة الإنجليزية جزئية: عربية فقط في `VehicleOverviewCard` والبيانات الحية والفحص وإدارة الجهاز والتنبيهات وإعدادات المراقبة ونموذج التسجيل ومحرر الصورة والمنتقي. كما أن `TextAlign.right` ثابتة في المنتقي. | `lib/main.dart:64`، `lib/screens/home_widgets/vehicle_overview.dart:162`، `lib/widgets/vehicle_spec_form.dart:1024`، `lib/widgets/vehicle_picker.dart:271`، `lib/widgets/vehicle_picker.dart:656` | لا أثر حالياً لأن اللغة مثبتة على العربية؛ عند تفعيل الإنجليزية ستظهر شاشات مختلطة ومحاذاة خاطئة | ملفات ترجمة موحّدة (`intl`) قبل إتاحة تبديل اللغة، و`TextAlign.start` | متوسطة |
| `UIA-18` | مساران مختلفان لمسح الأكواد: تأكيد واحد في تبويب الأعطال، وتأكيدان مع إقرار وعرض سبب المنع في الفحص الشامل. وكود تصدير PDF مكرر في الشاشتين. زر المسح في الأعطال نصه داكن على الأحمر (2.91:1) وفي الفحص أبيض (5.1:1). | `lib/screens/faults_screen.dart:801`، `lib/screens/faults_screen.dart:920`، `lib/screens/faults_screen.dart:494`، `lib/screens/diagnostic_scanner_screen.dart:2034`، `lib/screens/diagnostic_scanner_screen.dart:1927` | سلوك غير متسق لإجراء لا رجعة فيه، ونص غير مقروء كفاية | مكوّن واحد مشترك للمسح وآخر للتصدير، و`foregroundColor: Colors.white` | متوسطة **انتهت (2026-12-17): أُزيل المسار من شاشة الأعطال، وبقي مسار الفحص الشامل.** |
| `UIA-19` | مؤشر توليد التقرير أبيض فوق زر معطّل خلفيته #EEEEEE في الوضع الفاتح: 1.16:1. | `lib/screens/faults_screen.dart:618` | لا يُرى أن التقرير قيد التوليد | حذف اللون الثابت | منخفضة |
| `UIA-20` | `busy` يشمل الاتصال وقراءة VIN والعداد، فيعرض تبويب الأعطال «جارٍ قراءة الأكواد من الجهاز...» أثناء عمليات أخرى ويخفي النتائج الحالية. | `lib/screens/faults_screen.dart:94`، `lib/controllers/app_controller.dart:1046`، `lib/controllers/app_controller.dart:1232` | رسالة غير صحيحة واختفاء القائمة مؤقتاً | حالة خاصة بقراءة الأكواد بدل `busy` العامة | متوسطة |
| `UIA-21` | مساحات لمس دون 48 (الحد المعتمد في `AppSizes.minTouchTarget`): زرا قراءة VIN والعداد 40، أزرار أدوات البروتوكول و«تسجيل» بكثافة `compact`، نجمة المفضلة 44، مؤشر الدوّار بعرض 30. | `lib/screens/home_screen.dart:865`، `lib/screens/home_screen.dart:957`، `lib/screens/vehicle_connection_card.dart:766`، `lib/screens/live_data_screen.dart:805`، `lib/screens/live_data_screen.dart:1434`، `lib/screens/home_widgets/vehicle_overview_carousel.dart:378` | ضغط خاطئ، خصوصاً داخل السيارة | توحيد 48 | منخفضة |
| `UIA-22` | محتمل: عناصر تستخدم `Semantics(button: true, excludeSemantics: true)` بلا `onTap`، فيُحذف إجراء الضغط من شجرة الوصول. شريط المساعد و`_SpecTile` يمرّران `onTap` صراحة. | `lib/screens/home_widgets/home_quick_tools.dart:112`، `lib/screens/home_widgets/vehicle_overview.dart:197`، `lib/screens/home_widgets/vehicle_overview_carousel.dart:368`، `lib/screens/home_widgets/vehicle_overview_carousel.dart:779`، `lib/screens/home_widgets/vehicle_overview_carousel.dart:879`، `lib/widgets/common.dart:767` | قد لا يُعلن قارئ الشاشة أنها قابلة للتفعيل؛ لم يُختبر بـ TalkBack أو VoiceOver | تمرير `onTap` إلى `Semantics` | متوسطة |
| `UIA-23` | بطاقات «غير متصل» و«لا مركبة» في البيانات الحية، و«لا مركبة» في الفحص الشامل، بلا زر ينقل إلى إدارة الجهاز أو اختيار المركبة. وزر الفحص المعطّل في تبويب الأعطال لا يذكر سبب تعطيله. | `lib/screens/live_data_screen.dart:306`، `lib/screens/live_data_screen.dart:315`، `lib/screens/diagnostic_scanner_screen.dart:406`، `lib/screens/faults_screen.dart:138` | طريق مسدود للمستخدم الجديد | إضافة إجراء كما في `_DisconnectedCard` | منخفضة |
| `UIA-24` | ورقتا تفاصيل الحساس وسجل الكشف وورقة التفضيلات لا تمرّر `sheetAnimationStyle`، خلافاً لبقية الأوراق. | `lib/screens/live_data_screen.dart:435`، `lib/screens/vehicle_connection_card.dart:128`، `lib/screens/notifications_screen.dart:1420` | تبقى حركة الورقة عند تفعيل «تقليل الحركة» | `AppMotion.sheetStyle(context)` | منخفضة |
| `UIA-25` | رابط `healthScore` يستدعي `popUntil` ثم `openHealthTab(context)`، لكن السياق يأتي من شاشة مدفوعة فوق الهيكل أو من `_BootShell` الأعلى منه، فلا يوجد `MainShellState` ضمن أسلافه و`selectTab` لا يُستدعى. الأمر نفسه لإجراء «درجة الصحة» من محادثة المساعد. | `lib/screens/home_widgets/vehicle_overview.dart:593`، `lib/screens/main_shell.dart:77`، `lib/main.dart:150`، `lib/screens/assistant_navigation.dart:236` | الضغط على تنبيه انخفاض درجة الصحة يعيد المستخدم إلى آخر تبويب كان فيه بدل فتح الصحة | مفتاح `GlobalKey<MainShellState>` أو متحكم تبويب مشترك بدل البحث في الأسلاف | متوسطة **أُصلح (2026-12-17): الرابط يفتح شاشة الصحة مباشرة.** |

### الشاشات: السجلات والصحة والتقارير

نسب التباين محسوبة من قيم الألوان بمعادلة WCAG.

| # | الوصف | الموقع | الأثر | الحل المقترح | الأولوية |
|---|---|---|---|---|---|
| `UIB-1` | حوار «إضافة سجل صيانة» يُغلق حتى عند فشل الحفظ (`Navigator.pop(context, record != null)`)، ويقرأ العداد بـ`double.tryParse` لا `parseLocalizedNumber`. إدخال عنوان فارغ يُضيع كل ما كُتب، وكتابة «١٢٠٠٠٠» أو «120,000» تحفظ السجل بلا عداد دون تنبيه | `lib/screens/health_screen.dart:1528`، `lib/screens/health_screen.dart:1532` | فقد بيانات المستخدم بصمت | إبقاء الحوار مفتوحاً مع رسالة تحت الحقل، واستعمال `parseLocalizedNumber` كما في مركز الصيانة | متوسطة |
| `UIB-2` | مؤشر مزامنة الرحلة يعرض «متزامنة» لكل رحلة كافية غير موجودة في صندوق الإرسال. إن حذف المستخدم رحلة مرفوضة من شاشة المزامنة، أو أسقطها حد الصندوق (300 عنصر)، تظهر «متزامنة» وهي لم تصل إلى الخادم | `lib/screens/trip_details_cards.dart:343`، `lib/screens/sync_status_screen.dart:94`، `lib/data/pending_submission_queue.dart:469` | معلومة خاطئة للمستخدم | حفظ حالة إرسال مؤكدة لكل رحلة، وعرض «غير مرسلة» عند الحذف | متوسطة |
| `UIB-3` | ألوان `AppColors.error/warning/success` الخام مستعملة نصاً وأيقونات دون `palette.readable`، فتبقى نسختها الفاتحة في الوضع الداكن (الافتراضي): 3.39 و3.47 و3.52:1 على البطاقة الداكنة بدل 4.5:1. أمثلة: حالة «متأخر» في الصيانة، شرائح خط الأساس، شارة الاكتمال، أعداد المزامنة، أقسام رد المساعد، أسباب التحليل | `lib/screens/maintenance_center_screen.dart:693`، `lib/screens/baseline_screen.dart:1411`، `lib/screens/trips_screen.dart:635`، `lib/screens/sync_status_screen.dart:312`، `lib/widgets/assistant_components.dart:366`، `lib/screens/ai_analysis_screen.dart:2236` | ضعف قراءة الحالات المهمة. اختبار التباين يفحص `palette.*` فقط فلا يلتقطه | استبدالها بـ`palette.error` وأخواتها، وإضافة فحص آلي يمنع `AppColors.<دلالي>` في الشاشات | متوسطة |
| `UIB-4` | ستة أزرار حذف تضبط الخلفية `AppColors.error` دون `foregroundColor`، فترث نص الثيم الداكن `#222831`: تباين 2.91:1 في الوضعين (الأبيض 5.1:1). `confirmAction` يعالجها صحيحاً | `lib/screens/trips_screen.dart:196`، `lib/screens/trip_details_cards.dart:454`، `lib/screens/maintenance_center_screen.dart:481`، `lib/screens/health_screen.dart:419`، `lib/screens/sync_status_screen.dart:86`، `lib/screens/vehicle_assistant_screen.dart:573`؛ والثيم `lib/theme/app_theme.dart:218` | نص زر الحذف صعب القراءة | استعمال `confirmAction(destructive: true)` | متوسطة |
| `UIB-5` | حالة «سليم/ضمن الموعد» في الوضع الداكن تُرسم بـ`oliveLight` = `#9CA3AF`، وهو نفس `darkTextMuted`. بقايا لوحة زيتونية قديمة: السليم وغير المعروف باللون نفسه. وكذلك قراءة ECU وخطورة `low/info` في خط الأساس (الأخيرة رمادية في الفاتح أيضاً) | `lib/screens/maintenance_center_screen.dart:697`، `lib/screens/maintenance_center_screen.dart:984`، `lib/widgets/remote_health_score_card.dart:173`، `lib/screens/baseline_screen.dart:1417` | ضياع التمييز اللوني؛ يبقى النص والأيقونة | استعمال `palette.success` و`palette.info` | متوسطة |
| `UIB-6` | زر «معاينة وطباعة تقرير الصحة PDF» يستدعي `generateReportPdf()` بلا خيارات، فينتج نوع `comprehensive` لا `vehicleHealth`، دون عرض خيارات إخفاء VIN واسم المركبة الموجودة في مركز التقارير، ويفتح الطباعة مباشرة بدل المعاينة المشتركة | `lib/screens/health_screen.dart:201`، `lib/controllers/app_controller.dart:1847` | تقرير مختلف عن اسم الزر، وVIN كامل دون سؤال | إعادة استعمال `showReportOptionsSheet` و`openPdfPreview` مع `ReportType.vehicleHealth` | متوسطة |
| `UIB-7` | إدخال الصيانة في مكانين منفصلين: «الصحة» تضيف سجلاً ولا تحدّث موعد البند ولا العداد، و«مركز الصيانة» يعرض السجل نفسه بلا حذف ولا تحقق | `lib/screens/health_screen.dart:1438`، `lib/screens/maintenance_center_screen.dart:339` | تباين متوقع بين السجل والخطة | مدخل واحد، أو ربط السجل ببند الخطة والعداد | متوسطة |
| `UIB-8` | لون الحالة نفسها يختلف بين المكوّنات: `attention` أزرق في بطاقة التقييم وكهرماني في بطاقة الخادم في الشاشة نفسها؛ وخطورة `low` زرقاء في الصحة وخضراء في المساعد ورمادية في خط الأساس ومحايدة (`onPrimary`) في التحليل | `lib/screens/health_screen.dart:1886`، `lib/widgets/remote_health_score_card.dart:175`، `lib/screens/health_screen.dart:1900`، `lib/widgets/assistant_components.dart:341`، `lib/screens/ai_analysis_screen.dart:79` | إشارات متضاربة | دالة واحدة `HealthStatus`/`FindingSeverity` → `StatusTone` | منخفضة |
| `UIB-9` | قراءات الخادم (حتى 2000) تُبنى `ListTile` دفعة واحدة داخل `Column` في `ListView` غير كسول، وكذلك بقية الأقسام | `lib/screens/vehicle_health_record_screen.dart:186` | تجمّد محتمل عند سجل كبير (لم يُقَس) | `SliverList.builder` أو أول 50 مع «عرض المزيد» | متوسطة |
| `UIB-10` | الشاشة نفسها تعرض `result.error` الخام بدل `FriendlyError`، ورموز `mode/status/startedAt` كما وردت، وتنسّق التواريخ بـ`DateFormat.yMd()` بلا لغة (نمط أمريكي شهر/يوم/سنة) وسط واجهة عربية | `lib/screens/vehicle_health_record_screen.dart:97`، `lib/screens/vehicle_health_record_screen.dart:63`، `lib/screens/vehicle_health_record_screen.dart:225` | نص تقني وتاريخ ملتبس | `ErrorBanner` و`formatRecordTime` وتسميات `ScanMode` | منخفضة |
| `UIB-11` | رسائل `SnackBar` تُطلق من داخل ورقة سفلية، فتظهر في `Scaffold` الذي تحتها وتحجبها الورقة: نتيجة حفظ ملاحظات الجلسة، نسخ الرد الخام، رفض مرفق المساعد | `lib/screens/ai_analysis_screen.dart:1594`، `lib/screens/history_screen.dart:486`، `lib/widgets/common.dart:1123`، `lib/screens/vehicle_assistant_screen.dart:1991` | المستخدم لا يرى النتيجة حتى يغلق الورقة (محتمل؛ لم يُجرَّب بصرياً) | إظهار النتيجة داخل الورقة | منخفضة |
| `UIB-12` | خيار «تقليل الحركة» داخل التطبيق والتقليل أثناء القيادة يعملان عبر `MediaQuery` فقط. 11 ملفاً تفتح أوراقاً سفلية بلا `sheetAnimationStyle`، وانتقال iOS `CupertinoPageTransitionsBuilder` لا يقرأ هذا الإعداد، فتبقى الحركة | `lib/screens/trips_screen.dart:648`، `lib/screens/health_screen.dart:902`، `lib/screens/ai_analysis_screen.dart:482`، `lib/screens/report_preview.dart:313`، `lib/theme/app_theme.dart:120` | الخيار جزئي الأثر | دالة فتح أوراق موحّدة، وغلاف لانتقال iOS | منخفضة |
| `UIB-13` | أسهم بالاتجاه الخاطئ في العربية: `chevron_left_rounded` و`chevron_right_rounded` في Flutter يحملان `matchTextDirection: true` فينعكسان تلقائياً. استعمال `chevron_left` للتقدّم يشير إلى الخلف في RTL، والاختيار اليدوي حسب الاتجاه يعكس مرتين | `lib/screens/settings_screen.dart:73`، `lib/screens/monitoring_settings_screen.dart:167`، `lib/screens/notifications_screen.dart:534`، `lib/screens/notifications_screen.dart:1566`، `lib/screens/home_widgets/home_quick_tools.dart:212`، `lib/screens/home_widgets/vehicle_overview_carousel.dart:596`، `lib/screens/home_widgets/vehicle_overview_carousel.dart:1001` | سهم «التالي» معكوس | `chevron_right_rounded` دائماً | منخفضة |
| `UIB-14` | اللغة مثبّتة على العربية والاتجاه مفروض، فكل نصوص `_Strings`/`AssistantStrings` الإنجليزية غير قابلة للوصول. ولو فُعّلت اللغة لبقي الاتجاه RTL ولظهرت تواريخ ومدد عربية وسط الإنجليزية | `lib/main.dart:64`، `lib/main.dart:79`، `lib/widgets/common.dart:1165`، `lib/screens/trip_route_screen.dart:232` | كود وترجمات تُصان بلا مستخدم. القيد مذكور في `CHANGELOG.md` و`TEST_REPORT.md` | إضافة خيار لغة مع حذف `Directionality` المفروضة وتوحيد التنسيق، أو التصريح بأن التطبيق عربي فقط | متوسطة |
| `UIB-15` | `_CodeLink` يغلّف `DtcCodeBadge` الذي يرسم أيقونة نسخ، لكن الضغط يفتح تفاصيل العطل | `lib/screens/ai_analysis_screen.dart:1342`، `lib/widgets/common.dart:889` | الأيقونة توحي بفعل آخر | خيار `showCopy: false` في الشارة | منخفضة |
| `UIB-16` | «سجل التشخيص» اسم لشاشتين مختلفتين: السجل المحلي، وزر سجل الخادم في بطاقة المركبة. وبحث السجل المحلي يطابق `d MMM yyyy` بينما المعروض يبدأ باسم اليوم والشهر كاملاً | `lib/screens/history_screen.dart:69`، `lib/screens/home_widgets/vehicle_card.dart:91`، `lib/screens/history_screen.dart:54` | التباس؛ وبحث بنص ظاهر قد لا يجد شيئاً | تمييز الاسمين، والبحث في `formatRecordTime` | منخفضة |
| `UIB-17` | تكرار مكوّنات: خمسة نسخ من حوار «بعض شروحات الأعطال غير متاحة»، ولافتات خاصة (`_NoticeBanner`، `_WarningBanner`، `_Notice`، `_DismissibleNotice`) رغم أن `DiagNotice` يدعم `onDismiss`، وشرائح خاصة (`_Chip`، `_Pill`، `CompletenessChip`) بجانب `DiagTag` | `lib/screens/health_screen.dart:206`، `lib/screens/reports_center_screen.dart:293`، `lib/screens/trips_screen.dart:885`، `lib/screens/maintenance_center_screen.dart:854`، `lib/screens/baseline_screen.dart:1129`، `lib/screens/sync_status_screen.dart:218` | النسخ الخاصة هي مصدر المشكلة UIB-3 | الاستبدال بالمشترك | منخفضة |
| `UIB-18` | إبهام المفتاح المختار أبيض على مسار `#FFD369` في الداكن، وعلامة ✓ صفراء على الأبيض: 1.42:1 | `lib/theme/app_theme.dart:272`، `lib/theme/app_theme.dart:288` | الحالة تُفهم من الموضع واللون فقط | إبهام `onAccentControlColor` في الداكن | منخفضة |
| `UIB-19` | التعليق يقول إن `FilledButton.tonal` لا يتأثر بالثيم، لكن `filledButtonTheme` يُطبَّق على النوعين في نسخة Flutter المثبّتة، فتظهر الأزرار الثانوية الثلاثة بتعبئة الإبراز الأساسية | `lib/theme/app_theme.dart:210`، `lib/screens/home_screen.dart:1179`، `lib/screens/home_widgets/vehicle_card.dart:155`، `lib/screens/home_widgets/vehicle_overview_carousel.dart:573` | أكثر من إجراء أساسي ظاهر في الشاشة نفسها | تمرير نمط `tonal` صريح | منخفضة |
| `UIB-20` | أزرار داخل `SizedBox(height: 44/46)` مع حشو رأسي 12: أقل من هدف اللمس 48، وقد يُقص النص عند تكبير 1.6 أو عند التفاف تسمية طويلة | `lib/screens/baseline_screen.dart:1016`، `lib/screens/trips_screen.dart:343`، `lib/screens/health_screen.dart:734`، `lib/screens/ai_analysis_screen.dart:803` | مخالف لتعليق `lib/theme/app_theme.dart:110` ولـ`DESIGN_SYSTEM.md`؛ القص محتمل | حذف الارتفاع الثابت | منخفضة |
| `UIB-21` | حشوات غير اتجاهية `fromLTRB(14, 12, 6, …)` صُممت لقائمة على اليمين؛ في RTL تكون القائمة يساراً فتنعكس المسافات | `lib/screens/trips_screen.dart:519`، `lib/screens/maintenance_center_screen.dart:1265` | محاذاة غير متوازنة | `EdgeInsetsDirectional.fromSTEB` | منخفضة |
| `UIB-22` | عناصر غير مستعملة: `ContentConstraint`، `AppBreakpoints.of`، `AppWindowSize`، `AppMotion.instant`، والملف الفارغ `assets/icons/obd_logo.svg`؛ ورقم الإصدار مكتوب يدوياً في الإعدادات | `lib/theme/app_tokens.dart:168`، `lib/theme/app_tokens.dart:151`، `lib/theme/app_tokens.dart:139`، `lib/widgets/app_motion.dart:16`، `lib/screens/settings_screen.dart:109` | صيانة؛ ورقم الإصدار قد يختلف عن `pubspec.yaml` لاحقاً. عمود المحتوى 760 الموثّق غير مطبّق على اللوحي | تطبيق `ContentConstraint` أو حذفه، وقراءة الإصدار وقت البناء | منخفضة |
| `UIB-23` | `TextEditingController` يُتلف فور عودة `showDialog` بينما حركة الإغلاق مستمرة | `lib/screens/health_screen.dart:1542`، `lib/screens/vehicle_assistant_screen.dart:549` | محتمل: خطأ «used after being disposed» في وضع التطوير إن أُعيد البناء أثناء الإغلاق | حوار `StatefulWidget` يملك متحكماته كما في مركز الصيانة | منخفضة |
| `UIB-24` | خط Amiri مضمّن دون ملف ترخيصه، بخلاف Inter وTajawal | `assets/fonts/Amiri-Regular.ttf`، `assets/fonts/Amiri-Bold.ttf` | محتمل: نقص في متطلبات الترخيص عند التوزيع | إضافة نص الترخيص الأصلي بعد التحقق منه | منخفضة |

<a id="s22"></a>

## 22. التوصيات والميزات المستقبلية

لا شيء هنا منفّذ. «تحسين» يعني أن الميزة موجودة وتحتاج إكمالاً، و«جديد» يعني أنه لم يُعثر لها على تنفيذ في الكود.

| # | الاسم | النوع | الوصف | فائدة المستخدم | متطلبات تقنية | التوافق مع البنية | Freematics ONE+ | الخادم | الفيرموير | التعقيد | الأولوية | الأثر |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | موثوقية التنبيهات | تحسين | تقييم كل قاعدة على آخر قيمة حديثة للحساس بدل قيم الدورة وحدها، واختبارات بإيقاع القراءة الفعلي | تنبيه البطارية والشحن والوقود يعمل | تعديل `LiveAlertEvaluator` أو اللقطة التي تصله | عالٍ | نعم | لا | لا | منخفض | حرجة | كبير جداً |
| 2 | حسابات المستخدمين والملكية | جديد | تسجيل دخول، ورمز وصول لكل طلب، وربط المركبة بمالكها | خصوصية واستعادة البيانات على هاتف جديد | شاشات دخول وتخزين آمن للرمز؛ `bearerToken` جاهز في عميلين | جيد | نعم | نعم، أساسي | لا | عالٍ | حرجة | كبير جداً |
| 3 | أمان رابط الجهاز | تحسين | اقتران BLE مشفّر، ومنع قراءة كلمة مرور Wi-Fi، وتأكيد للأوامر الحساسة | لا يتحكم غريب بالجهاز | تعامل التطبيق مع الاقتران على المنصتين | جيد | نعم | لا | نعم | متوسط | حرجة | كبير |
| 4 | التحكم في رفع بيانات الجهاز | تحسين | إيقاف الرفع افتراضياً، ومفتاح واضح في إدارة الجهاز | خصوصية | أمر BLE جديد وواجهة بسيطة | جيد | نعم | لا | نعم | منخفض | عالية | كبير |
| 5 | بقاء الجهاز نشطاً أثناء الجلسة | تحسين | لا سكون والتطبيق متصل أو المحرك يعمل | انقطاعات أقل في الزحام | — | جيد | نعم | لا | نعم | منخفض | عالية | كبير |
| 6 | مركز الإنذار المبكر | تحسين | جمع مؤشرات التدهور (الانحراف عن معتاد السيارة، اتجاه البطارية وخليط الوقود) في صفحة واحدة، مع ملخص يومي محلي لأشهر. ثلاثة تصاميم عُرضت على المالك وأُجّل الاختيار | معرفة الضعف قبل كود العطل | تخزين ملخصات، ومرجع محلي لا يحتاج إرسالاً يدوياً | جيد؛ `detectBaselineDrift` موجود | نعم | اختياري | لا | متوسط | عالية | كبير |
| 7 | قاعدة بيانات محلية | تحسين | نقل القراءات والجلسات والرحلات من `SharedPreferences` إلى SQLite مع ترحيل | سرعة وسجل أطول وأمان من التلف | حزمة قاعدة بيانات وخطة ترحيل | متوسط؛ المستودعات تعزل التغيير | لا علاقة | لا | لا | عالٍ | عالية | كبير |
| 8 | التحقق من هوية السيارة | تحسين | قراءة رقم الهيكل عند كل اتصال ومقارنته بالمركبة المختارة | لا تختلط بيانات سيارتين | استدعاء `_readVinFromEcu` بعد المصافحة | عالٍ | نعم، إن أعادت السيارة VIN | لا | لا | منخفض | عالية | كبير |
| 9 | الرحلات للهجينة والكهربائية | تحسين | بدء الرحلة وانتهاؤها بالسرعة أيضاً | رحلات صحيحة لهذه السيارات | تعديل `TripRecorder` | عالٍ | نعم | لا | لا | منخفض | متوسطة | متوسط |
| 10 | استعادة كاملة على هاتف جديد | تحسين | استيراد بنود الصيانة والرحلات وخط الأساس | عدم فقد السجل | قراءة الحقول الموجودة في الرد ودمجها | جيد | لا علاقة | نعم | لا | متوسط | عالية | كبير |
| 11 | تقارير الأعطال التقنية للتطبيق | جديد | معالج أخطاء عام وتقرير مجهول بموافقة المستخدم | إصلاح أسرع | معالج في `main()` وخدمة استقبال | عالٍ | لا علاقة | نعم أو خدمة خارجية | لا | منخفض | عالية | كبير |
| 12 | تحديث فيرموير الجهاز من التطبيق | جديد | نقل الصورة والتحقق من بصمتها عبر BLE أو Wi-Fi | لا حاجة إلى حاسوب | تدفق تحديث مع استعادة عند الفشل | متوسط | يحتاج تأكيد تقسيم الذاكرة | استضافة الصور | نعم | عالٍ | متوسطة | كبير |
| 13 | تنبيهات الركن والحركة | جديد | استخدام حساس الحركة والموقع في الجهاز لرصد تحريك السيارة وهي متوقفة | أمان | الجهاز يحتاج شبكة ليبلّغ من بعيد | متوسط | العتاد يدعم MEMS وGNSS؛ يحتاج تحققاً | نعم | نعم | عالٍ | منخفضة | متوسط |
| 14 | أسلوب القيادة | جديد | رصد التسارع والكبح الحاد من السرعة، ثم من حساس الحركة | قيادة أوفر وأهدأ | حساب من اللقطات الموجودة؛ دقته محدودة بفاصل القراءة | جيد | نعم | اختياري | اختياري | متوسط | متوسطة | متوسط |
| 15 | الواجهة الإنجليزية | تحسين | إكمال النصوص وفتح اختيار اللغة وتحرير الاتجاه | مستخدمون جدد | توحيد النصوص في ملفات ترجمة | متوسط | لا علاقة | لا | لا | متوسط | منخفضة | متوسط |
| 16 | تشخيص خاص بالمصنّع | تحسين | توسيع UDS إلى ABS وSRS وناقل الحركة لشركات محددة | فحص أعمق | بيانات مصنّع مرخّصة وعناوين وحدات | متوسط | محدود؛ يحتاج تجربة على سيارات | قاعدة تعريفات | نعم | عالٍ جداً | منخفضة | كبير لفئة محددة |
| 17 | فحص آلي لكل التزام (CI) | جديد | تشغيل التحليل والاختبارات والبناء تلقائياً | جودة أعلى | ملف إعداد واحد | عالٍ | لا علاقة | لا | يشمل `firmware_tests` | منخفض | عالية | متوسط |

<a id="s23"></a>

## 23. نتائج الاختبار والتحقق

### ما شُغّل فعلاً

| الفحص | الأمر أو الطريقة | النتيجة |
|---|---|---|
| تحليل الكود | `flutter analyze` (2026-12-16) | لا ملاحظات في `lib` و`test`. سبع ملاحظات في `video_production/capture` فقط: 3 تحذيرات و4 معلومات |
| اختبارات التطبيق | `flutter test -j 2` (2026-12-16) | **1108 ناجحة، 0 فاشلة**. آخر تشغيل 2026-12-17: **1436 ناجحة** |
| اختبارات الفيرموير على الحاسوب | `firmware_tests/run_tests.sh` والمخرجات خارج المشروع | مكتبة OBD: 38 اختباراً و219 تحققاً. محرك الكشف: 20 اختباراً و246 تحققاً. **0 فشل** |
| بصمات صور الفيرموير | مقارنة `SHA256SUMS` قراءةً | متطابقة في الإصدارات الثلاثة |
| الاعتماديات | `flutter pub outdated` | لا تعارض. توجد تحديثات غير مطبّقة ([القسم 3](#s3)) |
| المحاكي | بناء debug على iPhone 17 Pro (iOS 26.5) في جلسة العمل نفسها قبل الالتزام مباشرة | التطبيق يعمل، ولم تظهر أخطاء Flutter في السجل. البلوتوث غير متاح في المحاكي |
| البحث عن أسرار | بحث نصي في `lib` والمنصات والفيرموير | لم تظهر مفاتيح أو كلمات مرور |
| المراجع في هذا الملف | فحص آلي لوجود الملفات ومدى أرقام الأسطر، والروابط الداخلية، وأرقام المشاكل | 1251 إحالة كاملة المسار صحيحة، عدا `lib/obd_analysis_api.dart` المذكور عمداً لأنه لم يعد موجوداً. لا روابط مكسورة |
| مخططات Mermaid | مراجعة نصية فقط | 20 مخططاً، ولم تُعرض أو تُفحص بمحلل Mermaid |

### تجربة تنبيهات الجهد والوقود

شُغّل صنف `LiveAlertEvaluator` الفعلي من مشروع تجريبي خارج المستودع، بـ 120 لقطة في كل حالة وبفاصل ثانيتين.

| الحالة | إيقاع وصول القيمة | التنبيه |
|---|---|---|
| جهد 12.1 فولت والمحرك يعمل | كل دورة | انطلق `charging_low` |
| الحالة نفسها | كل دورتين، كما يقرأ التطبيق `BATT` | **لم ينطلق** |
| الحالة نفسها مع جهد ECU (PID 42) في كل دورة | يتبدل المصدر | **لم ينطلق** |
| جهد سكون 11.2 فولت | كل دورتين | **لم ينطلق** |
| وقود 5% | كل ثلاث دورات، كما يقرأ التطبيق | **لم ينطلق** |
| وقود 5% | كل دورة | انطلق `fuel` |
| حرارة 118°م | كل دورة، كما يقرأ التطبيق | انطلق `coolant` |

الاختبارات الآلية الحالية لا تكشف ذلك، لأنها ترسل القيمة في كل لقطة. ولم تُجرَّب الحالة على سيارة.

### ملاحظات على الاختبارات

- `test/street_map_test.dart` حساس للحمل: يفشل فيه أحياناً اختبار مختلف عند التشغيل بتوازٍ عالٍ، وينجح وحده (22 من 22). استخدم `-j 2`.
- لا اختبارات تكامل على جهاز (`integration_test`) ولا قياس تغطية.
- لا اختبار لإلغاء الفحص الشامل، ولا لإيقاع القراءة الفعلي مع التنبيهات، ولا لتبديل المركبة أثناء الجمع.

### ما لم يمكن التحقق منه

| يحتاج | الأمثلة |
|---|---|
| جهاز Freematics وسيارة | الاتصال والانقطاع الفعلي، وكشف البروتوكول، والفحص الشامل، ومسح الأكواد، وGNSS، والرحلات. تذكر وثائق المشروع محاولة ميدانية واحدة على Golf Mk4 لم تتصل |
| الخادم الحقيقي | كل ما في [القسم 11](#s11) و[القسم 14](#s14). وثائق المشروع تقول إن واجهات كثيرة غير منشورة |
| هاتف Android | الخدمة الأمامية، والأذونات، واستهلاك البطارية. لم يُبنَ APK ضمن هذا العمل |
| نظر بشري | التباين والقص وسلاسة الحركة. لم تُلتقط صور، حسب التعليمات |

<a id="s24"></a>

## 24. تقييم الجاهزية للإنتاج

**الحكم: غير جاهز للنشر العام. مناسب للتطوير ولتجربة محدودة مع مستخدمين يعرفون حدوده.**

| المعيار | الوضع | ما يلزم |
|---|---|---|
| اكتمال الوظائف | جيد | إصلاح الحرجة والعالية في [القسم 21](#s21) |
| صحة التنبيهات | غير كافٍ | `CORE-1` ثم تحقق على سيارة |
| استقرار الاتصال | متوسط | `UIA-1` و`FW-2`. إعادة الاتصال التلقائي منفذة ومختبرة بمنصة وهمية |
| الأمان | غير كافٍ | حسابات وملكية (`BE-1`) واقتران الجهاز (`FW-1`) |
| الخصوصية | غير كافٍ | سياسة خصوصية، و`FW-20`، و`DATA-2`، و`DATA-3` |
| الخادم | غير مؤكد | تأكيد المنشور من الواجهات واختبار تكامل حقيقي |
| التحقق الميداني | غائب | تجربة على عدة سيارات CAN وK-Line |
| النشر | غير جاهز | معرّف تطبيق حقيقي، ومفتاح توقيع إصدار، وترخيص `flutter_blue_plus` التجاري إن كان التطبيق ربحياً (`OBD-22`)، وترخيص خطي Amiri والأصوات (`UIB-24`) |
| الاختبارات الآلية | جيد | CI، واختبارات بإيقاع القراءة الفعلي |
| المراقبة بعد النشر | غائبة | تقارير أعطال التطبيق |

### ترتيب عمل مقترح

1. إصلاح `CORE-1` و`UIA-1` و`OBD-1` و`OBD-2` و`OBD-3`: أثر كبير وتعديل محدود.
2. تجربة ميدانية على سيارتين على الأقل، إحداهما CAN.
3. عزل المركبات: `CORE-2` و`CORE-3` و`CORE-5` و`CORE-6`.
4. الخادم: المصادقة والملكية، ثم `BE-2` و`BE-3` و`BE-4`.
5. إصدار فيرموير جديد يعالج `FW-1` إلى `FW-4` و`FW-20`.
6. الخصوصية والتوقيع ومتطلبات المتاجر.

<a id="s25"></a>

## 25. الخلاصة

DriveScope مشروع واسع ومنظّم من ناحية المنطق والاختبارات، وميزاته الأساسية موجودة فعلاً في الكود. الفجوة الرئيسية ليست في نقص الميزات، بل في ثلاثة أمور:

1. **التحقق الواقعي.** الاختبارات تمر كلها، ومع ذلك وُجدت قواعد تنبيه لا تعمل بإيقاع القراءة الفعلي. هذا يثبت أن الاختبار بقيم مثالية لا يغني عن التجربة على سيارة.
2. **الأمان والخصوصية.** لا مصادقة على الخادم ولا على البلوتوث، والبيانات المتداولة حساسة.
3. **عزل المركبات والحالة المركزية.** المتحكم الضخم يجعل أخطاء تبديل المركبة سهلة الحدوث.

### نصائح لمن يكمل التطوير

- ابدأ من [القسم 6](#s6) لمعرفة ما هو موجود، ثم من [سجل المكوّنات](#s9) قبل إنشاء مكوّن جديد.
- كل أمر إلى الجهاز يمر بـ `BleObdService.sendCommand`. لا تنشئ اتصالاً أو مؤقت قراءة ثانياً.
- كل إشعار يمر بـ `NotificationCenter`، وكل إرسال مؤجل بـ `PendingSubmissionQueue`.
- أي حقل جديد مرتبط بالمركبة يجب تصفيره في `_onActiveVehicleChanged`، والتحقق من هوية المركبة بعد كل `await`.
- `LiveSample` يحمل قيم الدورة الحالية فقط.
- اقرأ `Rules.md` قبل أي تغيير في التصميم أو حذف.

<a id="sa"></a>

## ملحق أ: الوثائق مقابل الكود

وثائق المشروع مفيدة، لكن بعضها سبق الكود أو تأخر عنه. عند التعارض، الكود هو المرجع.

### ملف `README.md`

قديم: يصف خمسة تبويبات وهوية زيتونية وصفحة رئيسية سابقة. الكود فيه ستة تبويبات ولوحة مختلفة.

### نواة التطبيق والمراقبة

| الوثيقة | الادعاء | الواقع في الكود |
|---|---|---|
| `VEHICLE_MONITORING_IMPLEMENTATION.md` §11 | المتحكم يشعر المستمعين عند تغيّر حالة المراقبة فقط لا مع كل دورة | `_liveTick` يشعر في نهاية كل دورة (`app_controller.dart:3454`)، وسجل BLE يضيف إشعارات كل 300 مللي ثانية |
| الوثيقة نفسها §4.2 و§6 | قراءة الحساسات كل 5 ث، ونحو 10 ث للقديم | فاصل متكيّف: 2 و4 و5 ث في الواجهة، و5 و8 و10 ث في الخلفية |
| الوثيقة نفسها §4.2، و`SENSOR_ANOMALY_DETECTION.md` | قواعد الجهد والوقود والخليط تعمل بعد 3 أو 5 قراءات | لا تبلغ العدد مع نمط القراءة في v2 (المشكلة CORE-1). و`AUTOMATIC_LIVE_DATA_COLLECTION_IMPLEMENTATION.md` يوثق قراءة الوقود كل ثالث دورة دون ذكر هذا الأثر |
| تعليق `main_shell.dart:63` | خمسة تبويبات | ستة تبويبات |
| `DRIVESCOPE_COMPLETE_PROJECT_DOCUMENTATION.md` | يفترض أنه الوثيقة النهائية | محتواه الحالي هو نص المتطلبات نفسه لا توثيق |

### الاتصال والتشخيص

| الوثيقة | ما تقوله | الواقع في الكود |
|---|---|---|
| `BLUETOOTH_PROTOCOL_SPECIFICATION.md` §3 | أوامر المستخدم بأولوية `high` | `executeCommand` يرسل بـ `normal`. `high` للمصافحة وأدوات الكشف فقط (`app_controller.dart:1136`) |
| نفسها §9 | المصافحة بلا إعادة | `VER?` يُعاد حتى 5 مرات (`ble_obd_service.dart:938`) |
| نفسها §2.4 | يُهمل كل رد وسمه لا يطابق | الطلب المرسل بلا وسم يقبل أي رد، حتى الموسوم (`:1597`) |
| نفسها §10 | التطبيق لا يعرض رد `02` القديم كإطار تجميد | الفحص الأول على v1 يحفظه في `freezeFrameCodes` (`app_controller.dart:2859`، `:3017`) |
| نفسها، الرأس و§8 | الفيرموير 5.2.0 | الكود الحالي `5.2.1` (`telelogger.ino:52`) |
| نفسها، و`DEVICE_CAPABILITIES.md`، و`PROTOCOL_DETECTION_ANALYSIS.md` | لم يُجر أي اختبار على جهاز | `PROTOCOL_COMPATIBILITY_MATRIX.md` §6 تذكر سجلين ميدانيين من مركبة Golf لم ينجح فيهما الاتصال |
| `DEVICE_CAPABILITIES.md` §3 | المراقبة في الخلفية غير منفذة | منفذة على Android بخدمة أمامية `connectedDevice` |
| نفسها §3 | الموقع يُقرأ بعد موافقة المستخدم | `alwaysOn: true` بلا سؤال |
| نفسها §3 | CAL-ID متاح مباشرة | لا يطلبه التطبيق |
| نفسها §4 | قراءة حية كل ثانيتين | ذلك على v2 وCAN في الواجهة فقط، وبعد انتهاء الدورة السابقة |
| `PROTOCOL_COMPATIBILITY_MATRIX.md` الملخص | KW1281 خيار يدوي تجريبي | السجل الميداني في الوثيقة نفسها يذكر أن المعالج المساعد يرفض `ATSP 10`؛ التطبيق ما زال يعرض ما يعلنه الفيرموير |

### الفيرموير

| الوثيقة | الادعاء | الواقع في الكود |
|---|---|---|
| `FIRMWARE_MODIFICATIONS.md` §26، `DEVICE_CAPABILITIES.md` §3 | السجل على SD بصيغة Freematics الثنائية | ملف CSV نصي (`telestore.cpp:122-136`) |
| `DEVICE_CAPABILITIES.md` §1، `FIRMWARE_MODIFICATIONS.md` §1 | الربط بالمعالج المساعد UART أو SPI | ‏UART فقط، وSPI داخل `#if 0` ‏(`FreematicsPlus.cpp:959`) |
| `PROTOCOL_DETECTION_ANALYSIS.md` §10.1 | تفريغ المدخلات قبل كل أمر | فقط في `init` و`probePID` و`readPID` و`getProtocol`، وليس في التمرير أو `readDTC` أو `getVIN` |
| `BLUETOOTH_PROTOCOL_SPECIFICATION.md` §4 | تُحذف أوامر الاتصال السابق عند الانقطاع | الطابور فقط، ولا تُمسح الخانة المؤجلة `blePendingCmd` |
| `BLUETOOTH_PROTOCOL_SPECIFICATION.md` §7 | `ON` يخرج من السكون | يعيد تشغيل الجهاز ويقطع BLE. المذكور في §26 من وثيقة التعديلات أعم |
| `BLUETOOTH_PROTOCOL_SPECIFICATION.md` §7 و`FIRMWARE_MODIFICATIONS.md` | لا تنبيه على أن `WPWD?` يكشف كلمة المرور لأي جهاز قريب | `telelogger.ino:2165-2166` |
| `BLUETOOTH_PROTOCOL_SPECIFICATION.md`، `PROTOCOL_COMPATIBILITY_MATRIX.md` | الإصدار 5.2.0 ولا يوجد تحقق عتادي | الكود 5.2.1، والمصفوفة نفسها تذكر سجلين ميدانيين في §6 |
| وثائق الكشف | جولات كاملة حتى كل 300s | السكون بعد 180s من الوقوف يوقفها، ولم يُذكر هذا التفاعل |
| `Improve_Freematics_Firmware.md` | متطلبات الكشف والأدوات | منفذة في الكود. اتصال Golf Mk4 المطلوب لم يتحقق |

### الرحلات والصيانة والصحة والتخزين

| الوثيقة | ما تقوله | الكود |
|---|---|---|
| `ODOMETER_SYNCHRONIZATION_IMPLEMENTATION.md` §9 | التسجيل مفعّل افتراضياً عبر `autoRecordDefault: true`، ومن أوقفه يبقى موقفاً | لا وجود لـ `autoRecordDefault`؛ `alwaysAutoRecord: true` يتجاهل الإيقاف |
| نفسها §9 | أول تشغيل يضيف رحلات «انتهت» بعد آخر قراءة | الشرط أن تكون **بدأت** في وقت القراءة أو بعدها |
| `TRIP_ROUTE_AND_TELEMETRY_IMPLEMENTATION.md` §2 | الإحداثيات لا تغادر الهاتف | التطبيق لا يرسلها، لكن نسخ النظام الاحتياطي غير معطّل |
| نفسها §3 | عداد النهاية من ECU إن توفر | القراءة مرة في بداية الجلسة، فالنهاية تقديرية غالباً |
| `SENSOR_ANOMALY_DETECTION.md` §4 | نطاق خط الأساس من ≥ 30 عينة | الفحص موجود، لكن البند لا يصل قبل 60 عينة (`minReferenceSamples`) |
| `ODOMETER_SYNCHRONIZATION_BACKEND_REQUIREMENTS.md` §10 بند 7 | الخادم ما زال يخصم الرحلة المحذوفة | مطابق: الكود يعيد إضافتها محلياً في `_serverDisplay` |
| `lib/services/odometer_conflict_resolver.dart:16` | «الرحلة المحذوفة لا تضيف شيئاً» | معاكس لـ `contributions` في الملف نفسه |
| `lib/services/trip_log_controller.dart:56` | قراءة البداية تُقبل إن كانت خلال 60 ثانية | البداية تأخذ آخر قراءة أياً كان عمرها؛ الشرط للنهاية فقط |
| `lib/data/vehicle_spec_store.dart:8` | لا تُمسح بيانات تالفة بصمت | JSON تالف كلياً يُكتب فوقه عند أول حفظ |

وثائق `TRIP_ROUTE_AND_TELEMETRY_IMPLEMENTATION.md` §5 (أسباب الانتهاء والاكتمال) و`AUTOMATIC_LIVE_DATA_COLLECTION_IMPLEMENTATION.md` (تغذية الرحلات وخط الأساس من دورة واحدة) مطابقة للكود.

### الذكاء الاصطناعي

| الوثيقة | الادعاء | الواقع في الكود |
|---|---|---|
| `AI_VEHICLE_ASSISTANT_IMPLEMENTATION.md` §17 | لا يُرسل رقم الهيكل كاملاً | صحيح للمساعد ولتحليل الأكواد. التحليل متعدد الجلسات يرسله (`lib/controllers/app_controller.dart:5092`) |
| `AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md` §4 (A12) | الاقتراحات تُطلب في الرئيسية وفي المحادثة الفارغة | تُطلب من `VehicleAssistantScreen` فقط؛ فتح المحادثة من الشريط السريع لا يطلبها |
| المصدر نفسه (A13) | يُستعمل لاسترداد البث | الاسترداد يبدأ بـ A7، و A13 بعد رد 202 فقط |
| `AI_DIAGNOSTICS_AND_ASSISTANT_BACKEND_REQUIREMENTS.md` §9 | نطاقات 85 و65 و35 | البديل المحلي عند غياب النص يستعمل 85 و70 و40 |
| `AI_DIAGNOSTICS_AND_ASSISTANT_IMPLEMENTATION.md` §2 | النتائج تُحفظ وتُعرض في الفحوص المحفوظة | الإلحاق يفشل بصمت عند وجود كود معلّق أو دائم غير مخزّن (المشكلة AI-1) |
| `ai_car.md` | تحليل ذكي كامل لسجل محفوظ | واجهة فقط بلا محوّل خادم، وهو ما تقرّ به وثائق أحدث |
| `AI_DIAGNOSTICS_AND_ASSISTANT_BACKEND_REQUIREMENTS.md` §11 | جسم الخطأ `{success, message, requestId}` | الكود يتبع الغلاف الأحدث `{status, messages[]}` ويقرأ القديم أيضاً |
| `FRONTEND_API_REVIEW.md:37` | مسار تحليل عام `sendcoomend` | غير موجود في `lib/` |

### الخادم والمزامنة

**موثقة وغير مستدعاة من التطبيق:**

| النقطة | الوثيقة | الوضع |
|---|---|---|
| `POST /sendcoomend` (E1) | `BACKEND_API_REQUIREMENTS.md` §3، `FRONTEND_API_REVIEW.md` | موصوفة «مستدعاة»، لكن `lib/obd_analysis_api.dart` غير موجود ولا أثر للمسار في `lib/` |
| `/auth/register`، `/login`، `/refresh`، `/logout` | `BACKEND_REQUIREMENTS.md` §5.1 | لا عميل ولا شاشة دخول |
| تحليل سجل كامل `POST /vehicles/{id}/health-records/{id}/ai-analysis` | `updata_api.md` | واجهة `RecordAiAnalysisService` فقط، وتنفيذها الافتراضي يرمي «غير متاح» بلا طلب |
| `GET .../odometer/history` (NO3) | `ODOMETER_SYNCHRONIZATION_*` | لا عميل |
| مسارات الرحلات الأربعة `.../trips/{id}/route...` و`.../routes` | `TRIP_ROUTE_AND_TELEMETRY_BACKEND_REQUIREMENTS.md` | لا عميل، وعن قصد حتى تتوفر الملكية |
| `GET .../assistant/messages/{m}/sources` (A15) | `AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md` | اختيارية، لا عميل |
| `/vehicle-catalog/...` و`/vehicle-catalog/vin/{vin}` | `VEHICLE_CATALOG_BACKEND_REQUIREMENTS.md` | اختيارية، لا عميل |
| `timeline`، `assessments`، `predictions`، `reports`، `raw-uploads`، `sync`، `healthz`، `version`، `models`، `sensors/{key}/summary`، `dtcs/{code}/history`، `maintenance/{id}/verify` | `BACKEND_REQUIREMENTS.md` | مقترحات قديمة بلا عميل |
| `PUT .../scans/{scanId}` | `BACKEND_REQUIREMENTS2.md` | الكود يستعمل `POST .../scans` |

**تناقضات أخرى:**

1. `BACKEND_API_REQUIREMENTS.md` §3 يقول إن قراءات H5 و H8 و H11 و H12 غير مستدعاة. الكود يستدعيها من `VehicleHealthRecordScreen`.
2. `FRONTEND_API_REVIEW.md` ينص على أن `RemoteHealthRecordRepository` غير مُنشأ افتراضياً وعلى غياب إعادة المحاولة ومفاتيح التكرار. كلاهما تغيّر.
3. `BACKEND_REQUIREMENTS2.md` يطلب معرّف المركبة الخام في مسارات الصحة ويعرض `count`؛ الكود يرسل `vehicle:<id>` ويقرأ `totalCount`.
4. تعليقا `lib/data/health_record_repository.dart:16` و`lib/data/remote_health_repository.dart:11` يقولان إن المستودع البعيد غير مربوط، والأول ينفي وجود نقاط صحية. وتعليق `:31` يذكر `"status": "success"` بينما الكود يفحص القيمة المنطقية `true`.
5. `ODOMETER_SYNCHRONIZATION_FRONTEND_CHANGES.md` يصف قاعدة خادم تخصم الرحلة المحذوفة، والتطبيق يعيد إضافتها بقرار المالك. هاتف جديد لا يعرف الرحلة يعرض القيمة الأقل حتى يتغير الخادم.

كل نقطة يستدعيها الكود موثقة في إحدى وثائق المتطلبات. الاستثناء هو طلبات الأطراف الخارجية: Wikimedia وNHTSA موثقتان في وثائق المراقبة والكتالوج، ومربعات الخريطة وjsDelivr خارج وثائق الخادم.

**تكاملات متداخلة:**

- عميلان لعائلة `/health/vehicles/{v}` (`HealthBackendApi` و`RemoteHealthRecordRepository`) بصرامة غلاف وإعادة محاولة وأصناف أخطاء مختلفة.
- خمسة أصناف أخطاء شبكة مستقلة، وتحويل يدوي بين اثنين منها في `_sendVehicleSpecs` (`lib/controllers/app_controller.dart:596`).
- سجل قراءات العداد يُرسل مرتين: منفرداً عبر `odometer` وضمن `maintenance-plan`.
- `DtcAnalysisService()` يُنشأ مستقلاً في شاشة السجل (`lib/screens/vehicle_diagnostic_history_screen.dart:372`، `:429`)، فلا يرث `_contextRejected` ولا الخدمة المحقونة ولا سياق المركبة.
- مساران لتليمترية المركبة لا يستعملهما أحد بجانب `sensors` و`live-recordings`.

### الشاشات: الرئيسية والتشخيص والمراقبة

| الوثيقة | ما تقوله | الواقع في الكود |
|---|---|---|
| `UI_COMPONENT_REGISTRY.md` قسم `BottomNavigationBar` و`AINavigationTab` | «خمسة تبويبات» و`kAssistantTabIndex` (3) | ستة تبويبات والقيمة 4 (`lib/screens/main_shell.dart:38`). قسم لاحق في الوثيقة نفسها يذكر القيمة الصحيحة. |
| `UI_COMPONENT_REGISTRY.md` قسم `ViewAllToolsButton` | زر محدد بإطار لون الإبراز | `FilledButton` معبّأ بلون الإبراز (`lib/screens/home_widgets/home_quick_tools.dart:193`). `DESIGN_SYSTEM.md` يصفه صحيحاً. |
| `UI_COMPONENT_REGISTRY.md` قسم `QuickToolCard` | أيقونة `accentForegroundColor` على `accentContainerColor` | أيقونة `onAccentColor` على `accentColor` (`lib/screens/home_widgets/home_quick_tools.dart:140`) |
| `ANIMATION_GUIDELINES.md` جدول السحب للتحديث | «dashboard» ضمن شاشات التحديث | سحب الرئيسية يشغّل بحث BLE لا تحديثاً (المشكلة UIA-1) |
| تعليق `lib/screens/fault_details_screen.dart:432` | شرائح الخطورة تظهر للكود اليدوي أيضاً | لا تظهر (المشكلة UIA-8) |
| تعليق `lib/screens/vehicle_image_editor.dart:176` | الإطار بنسبة بطاقة المركبة (16:9) | البطاقة 3:2 منذ إعادة التصميم (المشكلة UIA-14) |

### الشاشات: السجلات والصحة والتقارير

**`UI_COMPONENT_REGISTRY.md`:** فُحص كل اسم بين علامتي كود، وكل مفتاح ومسار ملف. كل المفاتيح والملفات المذكورة موجودة. الأسماء التي لا وجود لها كصنف:

| الاسم | السطر في الوثيقة | الوضع |
|---|---|---|
| `TripRouteConsentCard` | 438 | حُذف؛ الوثيقة نفسها تذكر أنه استُبدل بـ`TripRoutesDeleteButton` |
| `TripFinalizationHandler` | 460 | لم يوجد قط؛ الوثيقة تقول إنه `TripLogController._finalize` |
| `TripTerminationReason` | 461 | لم يوجد قط؛ المقابل `TripEndReason` |
| `BottomNavigationBar` | 57، 265 | اسم وصفي؛ الفعلي `NavigationBar` داخل `MainShell` |
| `AINavigationTab`، `ToolsNavigationTab`، `HeaderNotificationsButton`، `AllToolsGrid`، `ToolGridItem`، `OdometerReadingSource` | متفرقة | أسماء في تعليقات الكود فقط، لا أصناف. البحث عنها ينجح لكنها غير قابلة للاستيراد، خلافاً لقول مقدمة الوثيقة إن كل اسم صنف أو دالة أو مفتاح |

السجل لا يذكر معظم مكوّنات هذا الجزء (الصحة، خط الأساس، التقارير، المزامنة، السجل، الإعدادات، التحليل الذكي، `app_motion.dart`)؛ الجداول أعلاه تكمله.

**`DESIGN_SYSTEM.md` و`ANIMATION_GUIDELINES.md`:**

| الادعاء | الواقع في الكود |
|---|---|
| §1.1: `primary` `#526D82`، الخلفية الداكنة `#172432`، البطاقة الداكنة `#27374D`… | لوحة قديمة. الصحيح جدول «Current colours» في §1.1a من الوثيقة نفسها، ويطابق `lib/theme/app_colors.dart:13` |
| «لا ألوان أو أحجام حرفية في الشاشات؛ المتبقي حجم الخط في PDF فقط» | بقي حجمان حرفيان في شاشة البداية (`lib/main.dart:309`، `lib/main.dart:320`) وزاوية 26 (`lib/main.dart:286`) |
| §4: أزرار «بلا ارتفاع ثابت وبحد أدنى 48» | أزرار كثيرة داخل `SizedBox(height: 44 أو 46)` (15 موضعاً في شاشات هذا الجزء)، مثل `lib/screens/baseline_screen.dart:1016` |
| §4: أزرار التأكيد الحاسمة بلون `palette.error` | ست حوارات تستعمل `AppColors.error` الخام (انظر المشاكل) |
| §5: `SensorSparkline` بخطوط مرجعية أدنى/متوسط/أعلى | خط متوسط واحد (`lib/widgets/health_chart.dart:95`) |
| §6: الشريط الجانبي «نفس الوجهات الخمس» | ست وجهات (`lib/screens/main_shell.dart:40`) |
| الحركة §4: الأوراق السفلية تستعمل `AppMotion.sheetStyle` | 11 ملفاً من 18 يفتح أوراقاً بلا `sheetAnimationStyle` |
| الحركة §10: هياكل لتحميل محتوى الشاشات | الرحلات وخط الأساس ومسار الرحلة تستعمل `CircularProgressIndicator` (`lib/screens/trips_screen.dart:73`، `lib/screens/baseline_screen.dart:86`، `lib/screens/trip_route_screen.dart:160`) |

<a id="sb"></a>

## ملحق ب: أسئلة لم تُحسم

أمور لا يمكن معرفتها من المستودع وحده.

### نواة التطبيق والمراقبة

1. هل يعيد الخادم التنبيهات التي رفعها التطبيق نفسه؟ يحدد ذلك خطورة المشكلة CORE-17.
2. هل يستمر جهاز Freematics في إبقاء البلوتوث متصلاً أثناء الاستعداد؟ يحدد ذلك الأثر الفعلي للمشكلة CORE-11.
3. قيمتا `minSdk` و`targetSdk` الفعليتان تأتيان من إصدار Flutter المثبت ولم تُستخرجا هنا.
4. سلوك الخدمة الأمامية مع وضع Doze وموفّرات بطارية المصنّعين، وبدء الخدمة من الخلفية بعد إعادة اتصال تلقائية على Android 12 فأعلى، لا يُعرفان من الكود.
5. مدى ظهور مشكلة الأداء 4 يحتاج قياساً بملف أداء على هاتف فعلي.

### الاتصال والتشخيص

هل يعيد المعالج المساعد الرؤوس كما يتوقع `ObdFrameParser`، وهل يقبل 5 PIDs في طلب واحد؟ يحتاج ذلك مركبة CAN.
- هل تصل ردود حقيقية أطول من مخزن الفيرموير (`rx[256]` في مسار `OBD` و`UDS`) مقطوعة؟ عندها تُهمل الرسالة غير المكتملة بصمت في التطبيق.
- ما قدر تأخر الردود الفعلي أثناء جولة كشف طويلة، وهل تكفي مهل 10 و14 ثانية؟
- هل تبقى مؤقتات إعادة الاتصال تعمل في خلفية Android بعد توقف الخدمة الأمامية؟ يعتمد على الجهاز وإعدادات البطارية.
- هل تفعّل تهيئة iOS الحالية إذن Bluetooth عند البناء؟ `Info.plist` يحوي المفتاحين المطلوبين، لكن لم يُجر بناء iOS للتحقق.
- هل التطبيق مخصص للاستخدام التجاري (المشكلة OBD-22)؟
- سبب فشل الاتصال بمركبة Golf المذكورة في الوثائق: ناقل السيارة أم المعالج المساعد؟ الوثائق تقترح اختباراً بجهاز ELM327 آخر.

### الفيرموير

1. هل يوحّد المعالج المساعد ردود K-Line لتشمل بايت العدد؟ يحدد ذلك صحة المشكلة FW-7.
2. هل يرفض مكدّس Bluedroid فعلاً كتابة أطول من 20 بايت أم يقبلها؟ القيمة 20 هي طول السمة المعلن فقط، ولم يُختبر السلوك هنا.
3. أي معامل جهد صحيح لوحدة المالك، 42 أم 45؟ يحتاج قياساً بجهاز فولتميتر.
4. هل المودم في وحدة المالك موجود فعلاً، وأي طراز؟ الاستنتاج من سجل الإقلاع فقط.
5. هل يتصل الجهاز بأي مركبة CAN؟ لا يوجد سجل موثق بذلك.
6. سبب فشل Golf Mk4: انقطاع K-Line في السيارة أم كلمات مفتاح لا يقبلها المعالج المساعد.
7. هل يعمل `ATH1` وتعدد PID و`ATSH` في فيرموير المعالج المساعد؟
8. مدة بقاء الجهاز على بطارية المركبة أثناء السكون مع إيقاظ الشبكة كل 900s غير معروفة.

### الرحلات والصيانة والصحة والتخزين

1. هل نُشرت على الخادم مسارات `odometer` و`trips?since=` و`DELETE trips` و`maintenance-plan` و`baseline`؟ الوثائق تقول إنها غير منشورة، ولم يُختبر الاتصال.
2. هل يدمج الخادم `odometerHistory` ويستبدل `items` كما تطلب الوثيقة؟ أثر المشكلة DATA-1 يعتمد على ذلك.
3. ما الحجم الفعلي لملف `SharedPreferences` وزمن الكتابة بعد أسابيع استخدام؟ الأرقام هنا محسوبة لا مقاسة.
4. هل تعمل قراءة GNSS والعداد PID `01A6` على السيارات المستهدفة؟ يحتاج قيادة فعلية.
5. هل يُستبعد مجلد Application Support من نسخ iCloud في إعدادات iOS؟ لا استثناء في كود Dart، ولم تُفحص الشيفرة الأصلية.
6. إضافات مثل `flutter_foreground_task` و`flutter_local_notifications` تحفظ حالتها بنفسها خارج هذا الجرد.
7. هل المطلوب إظهار رحلات الأجهزة الأخرى في القائمة؟ الكود يستخدمها للعداد فقط.

### الذكاء الاصطناعي

1. هل نُشرت واجهات المساعد ودرجة الصحة والتحليل متعدد الجلسات بعد تاريخ الوثائق؟ لم تُرسل أي طلبات للتحقق.
2. هل يقبل الخادم الحالي حقول السياق في `/api/analyze/dtc` أم يرفضها بـ 400 فيعمل المسار البديل دائماً؟ الوثيقة تذكر أن النسخة السابقة كانت ترفض.
3. ماذا يعيد الخادم لطلب مساعد فشل نهائياً ثم أُعيد بالمعرّف نفسه: محاولة جديدة أم الفشل الأصلي؟ إن كان الثاني فزر الإعادة بلا فائدة في هذه الحالة.
4. أي نموذج و prompts تعمل فعلياً على الخادم، وهل يُحجب رقم الهيكل المرسل في التحليل متعدد الجلسات قبل وصوله إلى النموذج؟
5. مدة احتفاظ الخادم بالمحادثات والملاحظات والأدلة، وهل يُحذف ذلك مع حذف المركبة؟
6. سلوك البث مع الاستضافة الفعلية والخلفية على Android/iOS. أسوأ مسار نظري لسؤال واحد يقارب 11 دقيقة (بث 3 دقائق، ثم ثلاث محاولات JSON بمهلة 120 ث، ثم استطلاع دقيقتين)، ويمكن إيقافه يدوياً.

### الخادم والمزامنة

1. أي نقاط النهاية منشورة فعلاً؟ لا يمكن معرفتها من المستودع، ولم يُستدعَ الخادم.
2. هل يطبّق الخادم أي ملكية اليوم؟ `updata_ui.md` يقول إن النقاط عامة، و`ODOMETER_SYNCHRONIZATION_FRONTEND_CHANGES.md` §9 يذكر أن الرمز اختياري وأن مركبة مالك آخر تعيد 404. التطبيق لا يرسل رمزاً في الحالتين.
3. هل يستبدل الخادم `items` بقائمة فارغة عند PUT الخطة، أم يدمج؟ هذا يحدد أثر المشكلة BE-3.
4. هل يشتق الخادم `dtcs` و`sensors` و`profile` من الجلسات المحفوظة؟ هذا يحدد أثر المشكلة BE-10.
5. هل يقبل الخادم أوضاع الفحص والحقول الجديدة؟ `BACKEND_API_REQUIREMENTS.md` §12 يقول إنه يرفض `comprehensive` و`liveSnapshot` وقت كتابته.
6. ما سياسة احتفاظ الخادم بالبيانات وبرسائل المساعد؟ لا ذكر لها في الكود، ولم أجد نص سياسة خصوصية في الملفات التي راجعتها.

### الشاشات: الرئيسية والتشخيص والمراقبة

هل السحب للتحديث في الرئيسية مقصود كبحث عن أجهزة أم بقايا من تصميم سابق؟ الأثر أعلاه مستنتج من تتبع الكود ولم يُجرَّب على جهاز.
- عبارة «السجل البعيد عام حالياً ولا يتمتع بخصوصية حساب» مكتوبة في الواجهة؛ لا يمكن تأكيد وضع الخادم الفعلي من هذا المستودع.
- هل يُراد تفعيل الإنجليزية؟ البنية الحالية تحمل نصوصاً جزئية لا تصل إلى المستخدم.
- هل ستُربط خدمة `RecordAiAnalysisService`، أم يُحذف زرها من تفاصيل الجلسة؟
- أثر إعادة بناء شاشة البيانات الحية كل ثانية على البطارية والسلاسة يحتاج قياساً على جهاز.
- سلوك قارئ الشاشة مع العناصر في المشكلة UIA-22 يحتاج تجربة فعلية.

### الشاشات: السجلات والصحة والتقارير

1. هل الإنجليزية مطلوبة فعلاً؟ تُكتب نصوصها وتُختبر في الملفات الأحدث، ولا يوجد في الواجهة ما يفعّلها.
2. هل ظهور أزرار `tonal` بلون الإبراز مقصود؟ التعليق والوثيقة يقولان عكس سلوك الثيم.
3. التباين الفعلي والقص عند تكبير الخط وسلاسة القوائم الطويلة محسوبة أو مستنتجة من الكود، وتحتاج تحققاً بصرياً على جهاز.
4. هل بقاء «سجل الصيانة» في شاشتين قرار منتج أم مرحلة انتقالية بعد إضافة مركز الصيانة؟
5. لم يُحدَّد من الكود مصدر الصوتين `drivescope_*.wav` ولا ترخيصهما.

