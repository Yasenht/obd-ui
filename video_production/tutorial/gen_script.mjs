// يولّد وثيقة المراجعة (HTML باتجاه RTL + Markdown) من scenes.mjs.
// الاستخدام: node video_production/tutorial/gen_script.mjs
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { SCENES, EXCLUDED } from './scenes.mjs';
import { timeline, fmt, stepLabel, BPM, BEAT } from './timing.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));
const tl = timeline(SCENES);
const total = tl.at(-1).end;
const esc = (s) => String(s ?? '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
const durTxt = (d) => `${String(d).replace('.', '٫')} ث`;

// ───────── قائمة الصفحات والميزات (من جرد الكود) ─────────
const INVENTORY = [
  ['البداية والتنقل', [
    ['الشاشة الافتتاحية (1.5 ث بحركة تكبير)', 'S02'],
    ['الرئيسية: بطاقة الترحيب بحالة الاتصال وزر الخطوة التالية', 'S02'],
    ['شريط التبويبات الخمسة: الرئيسية، الأعطال (بعدد الأكواد)، الصحة، السجل، الإعدادات', 'S13 · S20'],
  ]],
  ['الاتصال بجهاز التشخيص (إدارة الجهاز)', [
    ['البحث عن أجهزة البلوتوث، وتمييز أجهزة Freematics وقوة الإشارة', 'S03'],
    ['الاتصال والفصل وإعادة الاتصال بآخر جهاز', 'S03'],
    ['الكشف التلقائي لبروتوكول السيارة بمراحله الأربع', 'S04'],
    ['اختيار البروتوكول يدوياً، وإعادة المحاولة، والكشف الكامل، وإعادة الضبط، ومسح المحفوظ، وتصدير سجل الكشف', 'S05'],
    ['الفيرموير وقدراته، والتواصل مع المركبة (STAT?)، وإحصاءات الرابط، وسجل الاتصال', 'S05'],
  ]],
  ['المركبة', [
    ['اختيار مركبة والبحث برقم الهيكل أو الاسم', 'S06'],
    ['إضافة مركبة: قراءة VIN من السيارة، والاسم، والماركة والموديل والسنة بقوائم قابلة للبحث، وقراءة العداد', 'S07–S09'],
    ['صورة المركبة: المعرض أو الكاميرا، والقص، والمعاينة، واستعادة الصورة الافتراضية', 'S10–S11'],
    ['بطاقة المركبة: سنة الصنع، والعداد ومصدره، ورقم الهيكل مع شارة التحقق والنسخ', 'S12'],
    ['حالة المركبة: درجة الصحة، والأعطال، والصيانة، والتنبيهات، والمراقبة، وتفاصيل الاتصال', 'S13'],
    ['الأدوات الست والمزيد من الأدوات الست', 'S13'],
  ]],
  ['التشخيص', [
    ['الفحص الشامل للقراءة فقط: 15 خطوة مع التقدم والإلغاء', 'S14–S15'],
    ['لافتة العطل الحرج الثابتة: «عرض التفاصيل» و«تم الاطلاع»', 'S16'],
    ['نتيجة الفحص: المؤشرات الستة، ومصباح العطل والجاهزية، والأعطال حسب النظام، وإطارات التجميد، وMode 06، ووحدات التحكم، والعداد والمسافات، وسجل الخطوات', 'S17'],
    ['الإجراءات: شرح الأكواد، وحفظ الجلسة على الخادم، وتصدير PDF، ومسح الأكواد بتأكيدين', 'S18'],
    ['أنظمة المركبة: 15 نظاماً بحالاتها', 'S19'],
    ['تبويب الأعطال: البطاقات، والخطورة، وإطار التجميد، والمسح، والتقرير', 'S20'],
    ['تفاصيل العطل: المعنى، والخطورة، والأسباب، والأعراض، وخطوات التشخيص، والحلول، والتفاصيل التقنية', 'S21'],
  ]],
  ['البيانات الحية والتنبيهات', [
    ['جمع تلقائي للبيانات الحية عند الاتصال (جديد)', 'S22'],
    ['المفضلة: حتى ستة عدادات متحركة', 'S22'],
    ['كل القراءات: شرائح التصنيف، والرسوم الصغيرة، وحالة كل حساس (جديد)، والمتوسط التاريخي', 'S23'],
    ['تنبيه داخل التطبيق ولافتة حرجة عند القراءة غير الطبيعية', 'S24'],
    ['ورقة تفاصيل الحساس: الرسم، والإحصاءات، والنطاق المتوقع (جديد)، والمقارنة التاريخية، وسجل الحالة غير الطبيعية (جديد)', 'S25'],
    ['تسجيل جلسة القيادة والتسجيلات المحفوظة', 'S26'],
    ['مركز التنبيهات: التجميع حسب اليوم، والتصفية، والحذف بالسحب، والانتقال إلى السبب، والتنبيهات الحرجة النشطة', 'S27'],
    ['تفضيلات التنبيهات: تشغيل كل نوع أو إيقافه', 'S28'],
    ['المراقبة والتنبيهات: فحص كل 60 ثانية، وجمع تلقائي، ومراقبة في الخلفية، وإشعارات وصوت واهتزاز وتذكير', 'S28'],
    ['حدود التنبيه الخاصة بالمركبة', 'S29'],
  ]],
  ['الصحة والسجل والتحليل', [
    ['تبويب الصحة: الدرجة المحلية ودرجة الخادم، والعوامل والتوصيات، وتقييم 9 أنظمة، واتجاهات الحساسات، وسجل الأكواد، وسجل الإصلاح والتحقق، وجلسات الفحص', 'S30'],
    ['تبويب السجل: البحث، والتفاصيل، والرد الخام', 'S31'],
    ['سجل صحة المركبة على الخادم', 'S31'],
    ['التحليل الذكي للجلسات: الاختيار والتصفية، والمقارنة، والمعاينة، والإرسال، والنتيجة، والتحليلات السابقة', 'S32–S33'],
    ['المساعد الذكي: الأسئلة المقترحة، والمحادثات السابقة، والبث اللحظي، والمصادر، والإجراءات المقترحة', 'S34–S35'],
  ]],
  ['الصيانة والتقارير والمزيد', [
    ['مركز الصيانة: العداد، والملخص، والمتأخر والقريب، والجدول الكامل، وتسجيل صيانة، وتعديل الفترات، والسجل', 'S36'],
    ['خط الأساس الصحي: الانحرافات، والمقارنة قبل الإصلاح وبعده، والجمع المحلي', 'S37'],
    ['مركز التقارير: 9 تقارير في 3 أقسام، وخيارات الخصوصية والمحتوى، والمعاينة والطباعة والمشاركة', 'S38–S39'],
    ['سجل الرحلات: التسجيل التلقائي والمجاميع والتفاصيل', 'S40'],
    ['حالة المزامنة: ما ينتظر الإرسال، والمرفوض، و«مزامنة الآن»', 'S40'],
    ['الإعدادات: المظهر (فاتح/داكن/حسب النظام)، وتقليل الحركة، والاهتزاز، والمراقبة، والأدوات الفنية، والإصدار', 'S41'],
    ['حالات خاصة: الشاشات الفارغة، ورسائل الخطأ، ورسائل النجاح', 'S42'],
  ]],
];

const DEMO = [
  ['المركبة', '«سيارة العائلة»: Toyota Camry 2019، رقم هيكل مختلَق بصيغة صالحة 4T1B11HK5KU123456، عداد 103,513 كم.'],
  ['الجهاز', 'Freematics ONE+ (جهاز افتراضي في بيئة الالتقاط يرد بنفس صيغ الجهاز الحقيقي)، بروتوكول CAN 11-bit بسرعة 500 kbps.'],
  ['الأعطال', 'مؤكدة: P0301 (احتراق الأسطوانة 1)، P0420 (المحفز)، P0700 (ناقل الحركة)، C0035 (حساس سرعة العجلة)، B0001 (الوسادة الهوائية، حرج). معلّقة: P0171. دائمة: P0301.'],
  ['القيم الحية', 'دوران 780 ثم 3,100 rpm، حرارة 89°م ترتفع إلى 122°م لعرض التنبيه، جهد 14.1 فولت، وقود 38%.'],
  ['السجل', '3 جلسات فحص سابقة (قبل 124 و61 و18 يوماً) تكرر فيها P0301، و3 رحلات، و4 سجلات صيانة، ودرجة صحة 68/100.'],
  ['المساعد', 'محادثات سابقة بعناوين عربية: «لماذا ارتفعت حرارة المحرك؟» و«متى أغيّر زيت المحرك؟»، والسؤال المعروض: «لماذا يتكرر عطل P0301؟».'],
  ['الصور', 'رسم عام لسيارة سيدان، لا صورة لطراز حقيقي ولا لوحة أرقام.'],
  ['البيانات الشخصية', 'لا أسماء أشخاص ولا أرقام هواتف ولا حسابات. التطبيق نفسه لا يطلب حساباً.'],
];

const QUESTIONS = [
  ['الموسيقى', 'لم تُحدَّد مقطوعة، فاستُخدمت مقطوعة أصلية هادئة بلا كلمات (بيانو وأوتار ناعمة، 80 نبضة في الدقيقة) مركّبة برمجياً بالكامل، فلا تحتاج ترخيصاً (tutorial/music.mjs). لاستبدالها بمقطوعة مرخّصة: ضعها مكان out/audio/music_tutorial.wav وأعد الدمج.'],
  ['روابط المتاجر', 'لم تصل روابط، فالخاتمة تقول «قريباً على App Store و Google Play» دون شارات المتجرين. عند النشر تُضاف الشارات والرابط في storyboard.mjs (BRAND.S43).'],
  ['المدة', 'قاعدة القراءة (ثانية لكل 3 كلمات + ثانيتان) مع تغطية كل الصفحات أعطت 9:01 في النسخة الأولى. النسخة المنتَجة 7:00 بدمج المشاهد المتقاربة، ولا يقل أي مشهد عن زمن قراءة نصه.'],
  ['اسم التطبيق', 'استُخدم «DriveScope» كما يظهر في واجهة التطبيق وشاشته الافتتاحية.'],
];

// ───────── HTML ─────────
const swatches = [
  ['#172432', 'الخلفية الداكنة'], ['#27374D', 'الكحلي'], ['#526D82', 'الأساسي'],
  ['#9DB2BF', 'الثانوي'], ['#3E8E9E', 'لون الإبراز'], ['#7FCAD6', 'إبراز مضيء'],
  ['#DDE6ED', 'الحدود الفاتحة'], ['#F5F7FA', 'النص الفاتح'], ['#B84A4A', 'الحرج'],
];

const sceneRow = (s) => `
  <tr${s.isNew ? ' class="new"' : ''}>
    <td class="id"><b>${s.id}</b><span>${fmt(s.start)}</span><em>${durTxt(s.dur)}</em></td>
    <td class="panel">
      ${s.kicker ? `<div class="k">${esc(s.kicker)}</div>` : ''}
      <div class="t">${esc(s.title)}</div>
      ${s.step ? `<div class="step">${stepLabel(s.step)}</div>` : ''}
      <div class="b">${esc(s.body)}</div>
      <div class="meta">${s.words} كلمة · وقت القراءة ${s.read.toFixed(1)} ث${s.isNew ? ' · <span class="tag">ميزة جديدة</span>' : ''}</div>
    </td>
    <td class="phone">${esc(s.phone)}${s.hl && s.hl !== '—' ? `<div class="hl">✦ ${esc(s.hl)}</div>` : ''}</td>
  </tr>`;

let lastPart = '';
const rows = tl.map((s) => {
  const head = s.part !== lastPart ? `<tr class="part"><td colspan="3">${esc(s.part)}</td></tr>` : '';
  lastPart = s.part;
  return head + sceneRow(s);
}).join('');

const html = `<!doctype html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>DriveScope — سيناريو الفيديو التعريفي</title>
<style>
@font-face { font-family: 'Tajawal'; src: url('../../assets/fonts/Tajawal-Regular.ttf'); font-weight: 400; }
@font-face { font-family: 'Tajawal'; src: url('../../assets/fonts/Tajawal-Bold.ttf'); font-weight: 700 900; }
:root { --bg:#F5F7FA; --card:#fff; --ink:#27374D; --muted:#526D82; --line:#DDE6ED; --teal:#3E8E9E; --navy:#172432; }
* { box-sizing: border-box; }
body { margin:0; background:var(--bg); color:var(--ink); font: 16px/1.75 'Tajawal', 'Geeza Pro', 'Segoe UI', sans-serif; }
main { max-width: 1180px; margin: 0 auto; padding: 40px 28px 80px; }
h1 { font-size: 34px; margin: 0 0 6px; }
h2 { font-size: 24px; margin: 46px 0 14px; padding-bottom: 8px; border-bottom: 2px solid var(--line); }
h3 { font-size: 18px; margin: 22px 0 8px; color: var(--muted); }
.lead { color: var(--muted); font-size: 18px; margin: 0; }
.facts { display:flex; flex-wrap:wrap; gap:10px; margin:18px 0 0; }
.facts span { background:var(--card); border:1px solid var(--line); border-radius:999px; padding:4px 14px; font-size:14px; }
.facts b { color: var(--teal); }
.callout { background:#fff8ec; border:1px solid #e8c98e; border-radius:14px; padding:16px 20px; margin:22px 0; }
.callout h3 { margin-top:0; color:#8a5a12; }
.callout ol { margin:0; padding-inline-start:22px; }
.callout li { margin:6px 0; }
.card { background:var(--card); border:1px solid var(--line); border-radius:14px; padding:18px 22px; }
ul.inv { list-style:none; padding:0; margin:0; }
ul.inv li { display:flex; justify-content:space-between; gap:16px; padding:7px 0; border-bottom:1px dashed var(--line); }
ul.inv li:last-child { border-bottom:0; }
ul.inv li code { flex:none; font: 600 13px/1.9 ui-monospace, Menlo, monospace; color:var(--teal); direction:ltr; }
.grid2 { display:grid; grid-template-columns: 1fr 1fr; gap:16px; }
table { width:100%; border-collapse: separate; border-spacing:0; background:var(--card); border:1px solid var(--line); border-radius:14px; overflow:hidden; }
th, td { text-align:right; vertical-align:top; padding:12px 14px; border-bottom:1px solid var(--line); }
th { background:#eef3f7; font-size:14px; color:var(--muted); }
tr:last-child td { border-bottom:0; }
tr.part td { background:var(--navy); color:#F5F7FA; font-weight:700; font-size:15px; padding:8px 14px; }
td.id { width:92px; white-space:nowrap; }
td.id b { display:block; font: 700 15px ui-monospace, Menlo, monospace; direction:ltr; text-align:right; }
td.id span { display:block; font: 13px ui-monospace, Menlo, monospace; color:var(--muted); direction:ltr; text-align:right; }
td.id em { display:inline-block; margin-top:4px; font-style:normal; font-size:13px; background:#e6f2f4; color:#235d68; border-radius:6px; padding:0 8px; }
td.panel { width:42%; }
td.panel .k { font-size:13px; color:var(--teal); font-weight:700; }
td.panel .t { font-size:20px; font-weight:800; line-height:1.4; }
td.panel .step { display:inline-block; margin:4px 0; font-size:13px; font-weight:700; color:#fff; background:var(--teal); border-radius:999px; padding:0 12px; }
td.panel .b { margin-top:4px; }
td.panel .meta { margin-top:6px; font-size:12px; color:var(--muted); }
td.phone { font-size:15px; color:#34495e; }
td.phone .hl { margin-top:6px; font-size:13px; color:#235d68; }
.tag { background:#e6f2f4; color:#235d68; border-radius:6px; padding:0 6px; }
tr.new td.id { box-shadow: inset -4px 0 0 var(--teal); }
.excl td:first-child { width:34%; font-weight:700; }
.sw { display:flex; flex-wrap:wrap; gap:10px; }
.sw div { display:flex; align-items:center; gap:8px; font-size:13px; background:var(--card); border:1px solid var(--line); border-radius:10px; padding:6px 10px 6px 6px; }
.sw i { width:26px; height:26px; border-radius:7px; border:1px solid rgba(0,0,0,.08); }
.sw code { direction:ltr; font-size:12px; color:var(--muted); }
/* معاينة التخطيط */
.frame { position:relative; aspect-ratio:16/9; border-radius:16px; overflow:hidden; margin:14px 0 8px;
  background: radial-gradient(70% 90% at 80% 30%, rgba(82,109,130,.35), transparent 60%), linear-gradient(160deg,#0E1823,#172432 50%,#1F3042); }
.frame .ph { position:absolute; left:9%; top:7%; height:86%; aspect-ratio: 9/19.5; border-radius:28px; background:#0b1118;
  box-shadow: 0 20px 50px rgba(0,0,0,.5), inset 0 0 0 2px rgba(221,230,237,.15); }
.frame .ph::after { content:''; position:absolute; inset:7px; border-radius:22px; background: linear-gradient(#27374D 0 18%, #172432 18% 100%); }
.frame .tap { position:absolute; left:17%; top:44%; width:22px; height:22px; border-radius:50%; background:rgba(245,247,250,.55); box-shadow:0 0 0 3px rgba(127,202,214,.9); z-index:2; }
.frame .glow { position:absolute; left:11.2%; top:38%; width:14.5%; height:12%; border:2px solid #7FCAD6; border-radius:8px; box-shadow:0 0 18px rgba(127,202,214,.7); z-index:2; }
.frame .tx { position:absolute; right:7%; top:50%; transform:translateY(-50%); width:52%; color:#F5F7FA; }
.frame .tx .k { color:#7FCAD6; font-weight:700; font-size: clamp(11px, 1.3vw, 15px); }
.frame .tx .st { display:inline-block; margin:6px 0; font-weight:700; font-size: clamp(10px, 1.1vw, 13px); color:#0E1823; background:#7FCAD6; border-radius:999px; padding:0 10px; }
.frame .tx .t { font-weight:800; font-size: clamp(20px, 3.4vw, 40px); line-height:1.25; }
.frame .tx .b { margin-top:8px; color:#DDE6ED; font-size: clamp(12px, 1.6vw, 19px); line-height:1.6; }
.frame .bar { position:absolute; bottom:0; left:0; height:4px; width:31%; background:linear-gradient(90deg,#3E8E9E,#7FCAD6); }
.frame .dots { position:absolute; bottom:16px; right:7%; display:flex; gap:6px; }
.frame .dots i { width:22px; height:4px; border-radius:2px; background:rgba(221,230,237,.25); }
.frame .dots i.on { background:#7FCAD6; }
.cap { font-size:13px; color:var(--muted); }
@media (max-width: 760px) { .grid2 { grid-template-columns:1fr; } td.panel { width:auto; } }
</style>
</head>
<body><main>
<h1>DriveScope — سيناريو الفيديو التعريفي</h1>
<p class="lead">فيديو يشرح التطبيق خطوة بخطوة بالنص والصورة، دون تعليق صوتي. هذا هو السيناريو المعتمد كما أُنتج في <code>deliverables/DriveScope_TUTORIAL_AR.mp4</code>.</p>
<div class="facts">
  <span>المدة <b>${fmt(total)}</b></span><span><b>${tl.length}</b> مشهداً</span>
  <span>1920×1080 · 16:9 · 30 إطاراً/ث · MP4</span><span>موسيقى فقط، ${BPM} نبضة/دقيقة</span>
  <span>كل الانتقالات على الإيقاع (كل ${String(BEAT).replace('.', '٫')} ث)</span>
</div>

<div class="callout">
  <h3>قرارات الإنتاج</h3>
  <ol>${QUESTIONS.map(([k, v]) => `<li><b>${esc(k)}:</b> ${esc(v)}</li>`).join('')}</ol>
</div>

<div class="callout" style="background:#eef6f8;border-color:#a9d3dc">
  <h3 style="color:#235d68">أقسام طلبتها وليست في التطبيق</h3>
  <p style="margin:0">لن أخترع واجهات غير موجودة. التطبيق <b>لا يحتوي</b> على: تسجيل دخول أو إنشاء حساب أو استعادة كلمة المرور، وشاشات تعريف (Onboarding)، وملف شخصي للمستخدم، وتغيير اللغة، وإعداد خصوصية. البديل في السيناريو: مشهد البداية يوضح أن التطبيق يعمل دون حساب، و«ملف المركبة» (بطاقتها وصورتها وعدادها) يقابل الملف الشخصي، والإعدادات تعرض ما هو موجود فعلاً. التفاصيل في آخر الوثيقة.</p>
</div>

<h2>١. الشكل البصري</h2>
<div class="frame" aria-label="معاينة تخطيط المشهد">
  <div class="ph"></div><div class="glow"></div><div class="tap"></div>
  <div class="tx">
    <div class="k">الاتصال بجهاز التشخيص</div>
    <div class="st">خطوة ١ من ٢</div>
    <div class="t">ابحث واتصل</div>
    <div class="b">اضغط «إدارة الاتصال» ثم «البحث عن الأجهزة»، ثم «اتصال» بجانب جهاز Freematics. تتحول الحالة إلى «متصل».</div>
  </div>
  <div class="dots"><i class="on"></i><i class="on"></i><i class="on"></i><i></i><i></i><i></i></div>
  <div class="bar"></div>
</div>
<p class="cap">رسم تقريبي للتخطيط فقط. الهاتف في الفيديو يعرض شاشات التطبيق الحقيقية.</p>
<div class="grid2">
  <div class="card">
    <h3>التخطيط</h3>
    <ul>
      <li>الهاتف على اليسار داخل إطار جوال عام حديث (غير مطابق لأي جهاز تجاري)، ولوحة النص على اليمين لأنها أول ما تقرؤه العين في العربية.</li>
      <li>في اللوحة: تسمية القسم، ثم رقم الخطوة للعمليات المتسلسلة («خطوة ٢ من ٤»)، ثم العنوان بخط كبير، ثم الشرح من سطر إلى ثلاثة.</li>
      <li>أسفل الشاشة شريط تقدم رفيع، ونقاط تبيّن موضع القسم الحالي.</li>
      <li>الخلفية كحلية متدرجة بتوهج خفيف يتحرك ببطء، دون شبكة أو خطوط متحركة.</li>
    </ul>
  </div>
  <div class="card">
    <h3>الحركة</h3>
    <ul>
      <li>الانتقال بين المشاهد تلاشٍ متقاطع أو انزلاق خفيف (0٫75 ث) يقع على نبضة الموسيقى.</li>
      <li>النص يظهر بتلاشٍ وانزلاق بسيط قبل حركة الهاتف بنصف ثانية، ويبقى كاملاً حتى نهاية المشهد.</li>
      <li>كل لمسة: دائرة بيضاء شفافة بحلقة فيروزية تنبض في مكانها قبل الانتقال.</li>
      <li>التمرير بطيء (نحو 400 نقطة في الثانية) والكتابة حرفاً حرفاً.</li>
      <li>العنصر المهم يُبرز بإطار فيروزي مضيء أو بتكبير خفيف (1٫25 إلى 1٫4 ضعف) ثم يعود.</li>
    </ul>
  </div>
  <div class="card">
    <h3>الخط</h3>
    <p style="margin:0">Tajawal، وهو خط التطبيق نفسه (عريض 800 للعناوين، وعادي للشرح). الأرقام داخل لقطات التطبيق كما يعرضها، وأرقام الخطوات في اللوحة هندية: «خطوة ٢ من ٤».</p>
  </div>
  <div class="card">
    <h3>الألوان (من <code>lib/theme/app_colors.dart</code>)</h3>
    <div class="sw">${swatches.map(([c, n]) => `<div><i style="background:${c}"></i>${n} <code>${c}</code></div>`).join('')}</div>
  </div>
</div>

<h2>٢. الصفحات والميزات الموجودة في التطبيق</h2>
<p class="cap">من قراءة الكود في <code>lib/</code> مباشرة، لا من الوثائق. الرمز على اليسار هو المشهد الذي تظهر فيه.</p>
<div class="grid2">
${INVENTORY.map(([g, items]) => `<div class="card"><h3>${esc(g)}</h3><ul class="inv">${items.map(([t, ref]) => `<li><span>${esc(t)}</span><code>${ref}</code></li>`).join('')}</ul></div>`).join('\n')}
</div>

<h2>٣. السيناريو مشهداً مشهداً</h2>
<p class="cap">المدة محسوبة لكل مشهد: (عدد كلمات العنوان والخطوة والشرح ÷ 3) + 2 ث، ولا تقل عن 8 ث، وتزيد حين تحتاج حركة الهاتف وقتاً أطول، ثم تُقرَّب لأعلى إلى نبضة الموسيقى. المشاهد المعلّمة بخط فيروزي على الجانب ميزات أُضيفت بعد الفيديو السابق.</p>
<table>
  <thead><tr><th>المشهد</th><th>النص بجانب الهاتف</th><th>ما يظهر على الهاتف</th></tr></thead>
  <tbody>${rows}</tbody>
</table>

<h2>٤. الصوت</h2>
<div class="card"><ul>
  <li>لا تعليق صوتي ولا مؤثرات صوتية، موسيقى فقط.</li>
  <li>مستوى ثابت ومريح (‎−14 LUFS‎، المعيار الذي يطبّعه يوتيوب)، بداية تدريجية في أول 3 ثوانٍ ونهاية تدريجية في آخر 4 ثوانٍ.</li>
  <li>كل انتقال بين مشهدين يقع على نبضة، وبدايات الأقسام الكبيرة (الفحص، البيانات الحية، المساعد…) على بداية مازورة.</li>
  <li>إن أرسلت مقطوعة غير 80 نبضة/دقيقة، أقيس إيقاعها وأعيد تقريب المدد عليه تلقائياً.</li>
</ul></div>

<h2>٥. البيانات التجريبية</h2>
<div class="card"><ul class="inv">${DEMO.map(([k, v]) => `<li><span><b>${esc(k)}:</b> ${esc(v)}</span></li>`).join('')}</ul></div>

<h2>٦. ما لا يظهر في الفيديو ولماذا</h2>
<table class="excl"><tbody>${EXCLUDED.map(([a, b]) => `<tr><td>${esc(a)}</td><td>${esc(b)}</td></tr>`).join('')}</tbody></table>

<h2>٧. طريقة الإنتاج</h2>
<div class="card"><ul>
  <li>الشاشات من <b>التطبيق الحقيقي</b> نفسه: تُبنى ويدجتات التطبيق في بيئة <code>flutter_test</code> مع جهاز Freematics افتراضي وخادم تجريبي، وتُلتقط إطاراً بإطار بدقة الهاتف ×3، مع تسجيل موضع كل لمسة. هذه الأدوات موجودة من الفيديو السابق في <code>video_production/capture/</code> وسأوسّعها للمشاهد الجديدة.</li>
  <li>لقطات جديدة مطلوبة: الجمع التلقائي وحالة الحساسات وسجل الحالة غير الطبيعية، والرسم البياني للحساس، والإعدادات بالوضع الفاتح، والشاشات الفارغة ورسائل الخطأ، وتصفية التنبيهات وحذفها، وتسجيل الصيانة، والرحلات والمزامنة.</li>
  <li>المونتاج بقالب HTML جديد للتخطيط أعلاه (لوحة نص عربية وخطوات)، يُصوَّر بـ Chrome ويُرمَّز بـ ffmpeg إلى MP4 (H.264، AAC 48 kHz).</li>
  <li>قبل التصيير الكامل أرسل لك إطاراً من كل قسم للمراجعة.</li>
  <li>نسخة 4K ممكنة لأن اللقطات بدقة ×3، وتضاعف وقت التصيير.</li>
</ul></div>
</main></body></html>`;

fs.writeFileSync(path.join(here, 'TUTORIAL_SCRIPT.html'), html);

// ───────── Markdown ─────────
const md = [];
md.push('# DriveScope — سيناريو الفيديو التعريفي', '');
md.push(`المدة ${fmt(total)} · ${tl.length} مشهداً · 1920×1080 · 30 إطاراً/ث · موسيقى فقط (${BPM} نبضة/دقيقة).`, '');
md.push('النسخة المنسّقة للمراجعة: `TUTORIAL_SCRIPT.html`. مصدر النص والمدد: `scenes.mjs` و`timing.mjs`.', '');
md.push('## قرارات الإنتاج', '');
QUESTIONS.forEach(([k, v], i) => md.push(`${i + 1}. **${k}:** ${v}`));
md.push('', '## الصفحات والميزات', '');
for (const [g, items] of INVENTORY) {
  md.push(`### ${g}`, '');
  for (const [t, ref] of items) md.push(`- ${t} — \`${ref}\``);
  md.push('');
}
md.push('## السيناريو', '');
lastPart = '';
for (const s of tl) {
  if (s.part !== lastPart) { md.push(`### ${s.part}`, ''); lastPart = s.part; }
  md.push(`**${s.id}** · ${fmt(s.start)} · ${s.dur} ث${s.step ? ` · ${stepLabel(s.step)}` : ''}${s.isNew ? ' · ميزة جديدة' : ''}`, '');
  md.push(`- **العنوان:** ${s.title}`);
  md.push(`- **الشرح:** ${s.body}`);
  md.push(`- **على الهاتف:** ${s.phone}`);
  if (s.hl && s.hl !== '—') md.push(`- **الإبراز:** ${s.hl}`);
  md.push('');
}
md.push('## ما لا يظهر في الفيديو', '');
for (const [a, b] of EXCLUDED) md.push(`- **${a}:** ${b}`);
md.push('');
fs.writeFileSync(path.join(here, 'TUTORIAL_SCRIPT.md'), md.join('\n'));
console.log(`OK ${fmt(total)} — ${tl.length} scenes`);
