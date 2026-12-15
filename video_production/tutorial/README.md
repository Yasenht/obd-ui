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
