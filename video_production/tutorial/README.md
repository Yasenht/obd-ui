# فيديو «حالات وضع القيادة» (20 ديسمبر 2026)

أُعيد إنتاجه في 20 ديسمبر بعد إعادة تصميم وضع القيادة (شريط العدادات): 25 مشهداً، 4:47. أُضيفت مشاهد الشريط، وتنبيه الحرارة، وملء الشاشة أثناء القيادة، وورقة الكاميرات العشر، و«طريق بسيط»، وخيار «المجسّم أثناء القيادة». مسار المزوّد (CarImagesAPI) لا يظهر لأن الخادم لم يُبنَ بعد.

**الملف:** `deliverables/DriveScope_DRIVING_MODE_STATES_AR.mp4`، بمقاس 1920×1080، ومدته 4:47، وفيه 25 مشهداً، بنفس نظام الفيديوهات السابقة.

المجسّم في الفيديو مرسوم بمحرّك التطبيق الحقيقي (`assets/virtual_garage/engine.html`)، لا بصورة بديلة:

1. **الالتقاط** (`capture/drive_states_test.dart`، الفصول ch82–ch91، `CAPTURE_OUT=out_drive`). منصة WebView وهمية (`capture/garage_recorder.dart`) تجعل `WebGarageEngine` الحقيقي يعمل كما هو. مكان الصفحة لون مفتاح أخضر، وكل أمر يرسله التطبيق إلى المحرّك يُسجَّل في `out_drive/engine_<ch>.json` مع وقت كل لقطة ومكان المجسّم فيها. لم يُعدَّل `lib/`.
2. **رسم المجسّم** (`compositor/garage_replay.mjs replay`). يفتح `engine.html` في Chrome بلا واجهة، ويعيد الأوامر نفسها على ساعة يدوية تطابق ساعة الالتقاط، ويلتقط إطار المجسّم لكل لقطة بكثافة 1.25. قدرات النموذج تُقاس بالأمر `garage_replay.mjs probe` وتُحفظ في `out_drive/caps_modern_sedan.json`.
3. **الدمج** (`compositor/garage_composite.mjs`). ما بقي من الأخضر في كل بكسل هو مقدار ما يظهر من المجسّم. لقطات الواجهة الأصلية تُحفظ في `out_drive/shots_ui/`.

```bash
for ch in ch82 ch83 ch84 ch85 ch86 ch87 ch88 ch89 ch90 ch91; do CAPTURE_OUT=out_drive flutter test video_production/capture/drive_states_test.dart --plain-name $ch --timeout 480s; done
```

```bash
video_production/tools/drive_replay_all.sh
```

```bash
video_production/tutorial/make_feature.sh drive DriveScope_DRIVING_MODE_STATES_AR.mp4 "فيديو (حالات وضع القيادة)" 6
```

أُضيف إلى `demo_world.dart` المفتاح `DemoBodySignals` (الأبواب والأضواء)، مع `DemoAppController.setBody`. وأُضيف إلى `harness.dart` الخطاف `onShotHook`.

ملاحظة: مفتاح «رحلة تجريبية (نسخة التطوير)» يظهر في ورقة الإعدادات لأن الالتقاط يعمل بنسخة التطوير. لا يظهر في نسخة الإصدار.

# فيديوهات حالات الميزات: الصحة، خط الأساس، المزامنة، الأعطال (19 ديسمبر 2026)

أربعة فيديوهات منفصلة بنفس نظام فيديو «الفحص الشامل» (1920×1080، 30 إطاراً/ث، موسيقى فقط، شرح عربي بجانب الهاتف):

| الميزة | الملف في `deliverables/` | الالتقاط | الفصول |
|---|---|---|---|
| الصحة | `DriveScope_HEALTH_STATES_AR.mp4` | `capture/health_states_test.dart` | ch41–ch47 |
| خط الأساس | `DriveScope_BASELINE_STATES_AR.mp4` | `capture/baseline_states_test.dart` | ch51–ch57 |
| المزامنة مع الخادم | `DriveScope_SYNC_STATES_AR.mp4` | `capture/sync_states_test.dart` | ch61–ch66 |
| الأعطال | `DriveScope_FAULTS_STATES_AR.mp4` | `capture/faults_states_test.dart` | ch71–ch80 |

لكل ميزة `scenes_<name>.mjs` و`storyboard_<name>.mjs`، واللقطات في `out_<name>/`. الأدوات العامة: `build_timeline_feature.mjs <name>`، و`make_feature.sh <name> <file.mp4> "<title>" 6`، و`FEATURE=<name> tools/sheet_feature.sh`. والمساعدات المشتركة للالتقاط في `capture/feature_helpers.dart`.

مفاتيح جديدة في `demo_world.dart`: في `DemoBackend` (`offline`، `failStatus`، `failBody`، `failWhen`، `gate`، `baselineDelay`، `baselineOverride`، `baselineErrorStatus`، `healthScoreStatus`، `healthScoreOverride`)، وفي `DemoDtcAnalysisService` (`failure`).

```bash
for ch in ch41 ch42 ch43 ch44 ch45 ch46 ch47; do CAPTURE_OUT=out_health flutter test video_production/capture/health_states_test.dart --plain-name $ch --timeout 480s; done
```

```bash
video_production/tutorial/make_feature.sh health DriveScope_HEALTH_STATES_AR.mp4 "فيديو (حالات الصحة)" 6
```

ملاحظة: `toTop` في `feature_helpers.dart` يصعد بالمسافة المتبقية بالضبط؛ السحب الزائد عند القمة يشغّل «اسحب للتحديث» في شاشات الأعطال والصحة وخط الأساس.

# فيديو «حالات الفحص الشامل» (19 ديسمبر 2026)

**الملف:** `video_production/deliverables/DriveScope_FULL_SCAN_STATES_AR.mp4`، بمقاس 1920×1080 و30 إطاراً في الثانية. مدته 3:52، وفيه 21 مشهداً. موسيقى فقط، وشرح عربي بجانب الهاتف، بنفس مسرح الإصدار الثاني (`stage_v2.html`).

| الملف | الدور |
|---|---|
| `capture/scan_states_test.dart` | يلتقط الحالات من التطبيق الحقيقي: الفصول ch21 إلى ch31. |
| `scenes_scan.mjs` و`storyboard_scan.mjs` | نص المشاهد ولقطاتها. |
| `build_timeline_scan.mjs` | يكتب `out_scan/timeline_scan.json`. |
| `make_scan.sh` | يبني الفيديو كاملاً. |
| `tools/sheet_scan.sh` | ورقة معاينة للقطات من `out_scan/shots`. |

أُضيفت إلى `VirtualFreematics` في `demo_world.dart` ثلاثة مفاتيح: `overrides` (ردود بديلة لأوامر بعينها)، و`obdLinkDown` (المركبة لا ترد)، و`mode01Delay`.

```bash
for ch in ch21 ch22 ch23 ch24 ch25 ch26 ch27 ch28 ch29 ch30 ch31; do CAPTURE_OUT=out_scan flutter test video_production/capture/scan_states_test.dart --plain-name $ch --timeout 900s; done
```

```bash
video_production/tutorial/make_scan.sh 6
```

**خلل ظهر أثناء التصوير ثم أُصلح (19 ديسمبر 2026):** كان إلغاء الفحص قبل خطوة Mode 06 على مركبة CAN ينتهي برسالة «تعذر إكمال الفحص الشامل» بدل نتيجة «أُلغي الفحص»، بسبب `midReply!` في `lib/services/diagnostic_scan_service.dart`. صارت الخطوة تُسجَّل «متخطاة» عند الإلغاء قبل أول أمر فيها، واختبار الرجوع في `test/diagnostic_scan_service_test.dart` («الإلغاء أثناء …»). المشهد S09 أُعيد تصويره بعد الإصلاح.

# الفيديو التعريفي لـ DriveScope (بدون تعليق صوتي)

## الإصدار الثاني (14 ديسمبر 2026)

**الملف:** `video_production/deliverables/DriveScope_TUTORIAL_AR_V2.mp4`، بمقاس 1920×1080 و30 إطاراً في الثانية، ومدته 6:59، وفيه 40 مشهداً. موسيقى فقط، بألوان هوية التطبيق الحالية (الفحمي `#222831` والذهبي `#FFD369`). يطابق التطبيق بعد الرئيسية الجديدة، وتبويبَي «الأدوات» و«المساعد الذكي»، والرحلات ومساراتها، وسجل العداد.

**السيناريو المعتمد:** `TUTORIAL_SCRIPT_V2.html`، وتولّده `gen_script_v2.mjs` من `scenes_v2.mjs`.

ملفات الإصدار الثاني تعيش بجانب ملفات الأول ولا تغيّرها:

| الملف | الدور |
|---|---|
| `scenes_v2.mjs` | نص المشاهد ومددها. |
| `storyboard_v2.mjs` | لقطات كل مشهد. |
| `rects_v2.mjs` | مستطيلات الإبراز المقيسة يدوياً. |
| `build_timeline_v2.mjs` | يكتب `out_v2/timeline_tutorial_v2.json`. |
| `stage_v2.html` و`engine_v2.js` | المسرح بالألوان الحالية. |
| `make_tutorial_v2.sh` | يبني الفيديو كاملاً. |

اللقطات في `video_production/out_v2/`. أداة الالتقاط تكتب هناك افتراضياً، وتكتب في `out/` مع `CAPTURE_OUT=out`.

```bash
for ch in ch01 ch02 ch03 ch04 ch05 ch06 ch07 ch08 ch09; do flutter test video_production/capture/journey_test.dart --plain-name $ch --timeout 900s; done
```

```bash
video_production/tutorial/make_tutorial_v2.sh 6
```

ورقة معاينة للقطات: `video_production/tools/sheet_v2.sh out.jpg c2_card c3_faults …`.

### ملاحظات على التطبيق ظهرت أثناء إنتاج الإصدار الثاني

لم يُعدَّل أي ملف في `lib/` بسببها.

1. **زرّا بطاقة الترحيب بلا خط محدد.** الزران هما «الاتصال بالجهاز» و«إدارة الأجهزة» (`lib/screens/home_screen.dart`). يعرّف كل منهما `textStyle` محلياً دون `fontFamily`، فيرسمهما الجهاز بخط النظام بدل Tajawal وInter. أداة الالتقاط تملأ الخط في الصورة فقط.
2. **تفاصيل العطل تعرض نصوصاً إنجليزية خام.** تحت العناوين العربية تظهر أسماء حقول الخدمة (`possibleCauses`، `diagnosticSteps`…)، وقيم الخطورة والحالة كما تصل (`high`، `active`). هذا مقصود في الكود («يعرض كل حقول DtcFault كما هي»)، لكنه يظهر في الفيديو.

**الملف النهائي (نسخة الهاتف):** `video_production/deliverables/DriveScope_TUTORIAL_AR_VERTICAL.mp4`
- عمودي 1080×1920 بنسبة 9:16، بخلفية فاتحة من ألوان التطبيق.
- النص أعلى الشاشة والهاتف تحته.
- المدة 7:00، وفيه 43 مشهداً، بـ 30 إطاراً في الثانية.
- فيديو H.264 وصوت AAC بمعدل 48 kHz، موسيقى فقط مطبّعة على ‎−14 LUFS‎.

**النسخة الأفقية السابقة:** `video_production/deliverables/DriveScope_TUTORIAL_AR.mp4`، بمقاس 1920×1080 وخلفية داكنة. تُبنى بالأمر `make_tutorial.sh 6`.

للنسخة العمودية: `make_tutorial.sh 6 portrait`. تستخدم `stage_portrait.html`، والملف `out/timeline_tutorial_portrait.json` الذي يُخرجه `build_timeline.mjs portrait`.

**السيناريو المعتمد:** `TUTORIAL_SCRIPT.html`، وفيه قائمة الصفحات والميزات، ونص كل مشهد ومدته وما يظهر على الهاتف، وما لم يُعرض وسببه. توجد منه نسخة Markdown: `TUTORIAL_SCRIPT.md`.

## مصدر واحد للنص والتوقيت

| الملف | المحتوى |
|---|---|
| `scenes.mjs` | نص كل مشهد: القسم، والتسمية، ورقم الخطوة، والعنوان، والشرح، ووصف ما على الهاتف. |
| `timing.mjs` | قاعدة المدة: (عدد الكلمات ÷ 3) + 2 ث، ولا تقل عن 8 ث ولا تزيد عن 15 ث. تُقرَّب المدة لأعلى إلى نبضة الموسيقى (0.75 ث عند 80 نبضة في الدقيقة). |
| `storyboard.mjs` | اللقطات الحقيقية لكل مشهد، والتكبير، والإبراز، والتلاشي. |
| `rects.mjs` | مستطيلات الإبراز المقيسة من اللقطات. |
| `build_timeline.mjs` | يجمع ما سبق مع سجلات الالتقاط في `out/manifest_ch*.json`، ويُخرج `out/timeline_tutorial.json`. |
| `stage.html` و`engine.js` | المسرح: إطار الهاتف على اليسار، ولوحة النص العربية على اليمين، وأثر اللمس، والإطار المضيء، وشريط الأقسام. |
| `music.mjs` | موسيقى أصلية مركّبة برمجياً: بيانو وأوتار وباص خفيف. تبدأ جملة موسيقية جديدة مع بداية كل قسم. |
| `gen_script.mjs` | يولّد وثيقة السيناريو من `scenes.mjs`. |
| `make_tutorial.sh` | يبني الفيديو كاملاً. |

## إعادة البناء (من جذر المستودع)

التقاط الشاشات من التطبيق الحقيقي (9 فصول، قرابة 8 دقائق):

```bash
video_production/tools/capture_all.sh
```

تصيير الفيديو بستة أجزاء متوازية (قرابة 5 دقائق):

```bash
video_production/tutorial/make_tutorial.sh 6
```

تحديث وثيقة السيناريو بعد تعديل النص:

```bash
node video_production/tutorial/gen_script.mjs
```

معاينة إطارات قبل التصيير الكامل:

```bash
node video_production/compositor/render.mjs video_production/out/timeline_tutorial.json --stage video_production/tutorial/stage.html --still 30,120 --out /tmp/preview
```

لاستبدال الموسيقى بمقطوعة مرخّصة: ضع ملف WAV مكان `out/audio/music_tutorial.wav`، ثم أعد خطوة الدمج الأخيرة في `make_tutorial.sh`، أو احذف سطر `music.mjs` منها.

## ملاحظات على التطبيق ظهرت أثناء الإنتاج

لم يُعدَّل أي ملف في `lib/` بسببها.

1. **رسالة نجاح حفظ المركبة لا تُرى.** يعرضها نموذج الإضافة على الشاشة الرئيسية، وورقة «اختيار مركبة» المفتوحة فوقها تغطيها.
2. **تسميات محاور الرسم البياني في ورقة الحساس بلا خط محدد** (`lib/widgets/live_gauge.dart`، الدالة `_label` وتلميح القيمة).
   - على الجهاز تُرسم بخط النظام بدل Tajawal وInter.
   - في بيئة الالتقاط تظهر مربعات، لذلك لم يُعرض الرسم التفصيلي.
3. **`setState() called after dispose()` في `_MotionPressState`** (`lib/widgets/app_motion.dart:124`). تظهر عند انتهاء سحب على بطاقة قابلة للضغط خرجت من القائمة أثناء السحب.
4. **شاشتا «سجل تشخيص المركبة» و«تفاصيل التقرير التشخيصي»** تعرضان وسوماً وأسماء حقول إنجليزية خام، مثل `dtcScan • completed` و`vehicleSnapshot`.
5. **«تحليل السجل بالذكاء الاصطناعي» لجلسة واحدة** ينتهي دائماً بـ«غير متاح حالياً»، لأن كل الشاشات تمرّر `UnavailableRecordAiAnalysisService`.
