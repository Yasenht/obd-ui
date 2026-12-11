# Home screen redesign — shared spec for all five directions

DriveScope is an Arabic-first (RTL) Flutter app that pairs with a Bluetooth OBD-II
diagnostic dongle. Users are car owners (not mechanics) checking their car's health,
reading fault codes, tracking maintenance. This spec covers the **Home** tab only.
These are design proposals (static mockups), not production code.

Folder: `/Users/yasentalloua/Documents/obd-ui/design_proposals/01_home/`
Shared assets here in `_shared/`: `car.svg`, `render.sh`, this file.
Reference screenshots of the current screen (light + dark) were given to the lead
designer; the content inventory below is the complete, authoritative list.

## Hard rules
- Write only inside your own folder `design_proposals/01_home/0N_<slug>/`. Touch nothing
  else in the repository. No git commands.
- Network: only Google Fonts (fonts.googleapis.com / fonts.gstatic.com) may be loaded by
  the page. No other downloads, no npm/pip installs.
- Keep every element and action in the inventory. You may regroup, rename (clearer,
  shorter Arabic), merge duplicates or move things lower, but never drop a function, and
  never invent data, scores or features the app does not have.
- Depict exactly the state below (disconnected, nothing read yet). A beautiful, directive
  empty/disconnected state is part of the job.

## Page contract (required by render.sh)
```html
<html lang="ar" dir="rtl">
<style>
  html { background: <same as page bg>; }
  body { margin: 0 0 0 auto; width: 390px; }   /* pinned right, 390pt phone width */
</style>
<script>
  // theme comes from the URL hash: #light or #dark — set before first paint (in <head>)
  document.documentElement.dataset.theme = location.hash === '#dark' ? 'dark' : 'light';
  // after fonts load, publish the full scroll height for the renderer
  document.fonts.ready.then(() => document.documentElement.setAttribute(
    'data-page-height', Math.ceil(document.body.getBoundingClientRect().height)));
</script>
```
- One self-contained `index.html`: inline CSS, inline SVG. Fonts and icons from Google
  Fonts only (`&display=block`). Icons: Material Symbols (Rounded / Outlined / Sharp —
  your brief says which); the app uses Material icons, so every icon must exist there.
- Both themes are required, driven by CSS custom properties on `[data-theme]`.
- Full-length screen: phone status bar at top (time 2:11, signal, wifi, battery 22% — draw
  simply), then the content, then the bottom navigation + home-indicator bar as the last
  thing on the page (in normal flow, not fixed). The first 844px is what the user sees
  without scrolling — compose it deliberately; it must carry the most important things.
- Render: `bash /Users/yasentalloua/Documents/obd-ui/design_proposals/01_home/_shared/render.sh <abs index.html> <abs light.png> light 3`
  and the same for `dark.png` with `dark`. Then LOOK at both PNGs with the Read tool,
  fix what is wrong, re-render. At least two review passes. Static render: never leave an
  element hidden waiting for an entrance animation; describe motion in notes, and keep any
  demo animation behind a class that is not on the page at render time.

## The car image
`_shared/car.svg` is a side-profile sedan (front faces left = forward in RTL), coloured
through CSS variables (`--car-body`, `--car-body-2`, `--car-glass`, `--car-line`,
`--car-tire`, `--car-rim`, `--car-light-front`, `--car-light-rear`, `--car-shadow`).
Inline its markup (read the file) and style it to your direction (fills, line-art by
setting fills transparent and stroking `.car-body`, glow, reflection, etc.). It stands in
for the user's own uploaded photo, so the "custom photo" chip and an edit-photo control
must stay visible on/near it. Do not draw any real brand logo: the brand tile shows the
wordmark text `HYUNDAI` (in the app it is the catalog logo).

## Content inventory (current screen, top to bottom) and the state to show
1. **App bar**: app name `DriveScope`; connection status chip `غير متصل` with a
   bluetooth-off icon (tap → device management screen); notification bell with unread
   badge `7` (tap → notifications).
2. **Status hero** (contextual): greeting `مرحباً بك في مركز تشخيص سيارتك`; status
   sentence `جهاز التشخيص غير متصل — اتصل لقراءة حالة المركبة.`; primary action
   `إدارة الاتصال` (bluetooth-searching icon, opens device management).
   The action is contextual in the app: disconnected → إدارة الاتصال; connected with
   faults → عرض الأعطال; connected, no faults → فحص شامل. Show the disconnected one.
   Note: chip, sentence and button all say "not connected" today — consolidate.
3. **Vehicle card**:
   - brand tile (wordmark `HYUNDAI`), brand `HYUNDAI`, model `Sonata`, nickname `بوي`
   - switch-vehicle action (today an unlabeled ⇄ circle; opens a sheet to pick/add a car)
   - vehicle photo (custom), edit-photo action, chip `صورة مخصصة`
   - odometer `129,204 كم` with source chip `يدوي` (manual entry)
   - model year `2011`
   - VIN `KMHEC41BBBA229520` with copy action (render VIN LTR, e.g. `<bdi dir="ltr">`)
   - specs: `4 cyl`, `2.0L`, `YF`, `بنزين`, `أوتوماتيك`, `FWD` with edit-specs action
     (today one dot-joined string with broken bidi order — present as discrete items)
   - two actions: `سجل الصحة` (shield icon) and `سجل التشخيص` (history icon)
4. **Vehicle status overview** (currently below the fold): title `حالة المركبة`, subtitle
   `ملخص من آخر بيانات فعلية`
   - health score ring: no score yet → shows `غير كافٍ` (would show N `من 100`) — tap → Health tab
   - `الأعطال`: `لم تُقرأ بعد` (neutral) — tap → Faults tab
   - `الصيانة`: `لا خطة بعد` (neutral) — tap → maintenance center
   - `التنبيهات`: `7 غير مقروءة` (warning tone) — tap → notifications
   - `المراقبة`: `البلوتوث غير متصل` (neutral) — tap → monitoring settings
   - collapsible `تفاصيل الاتصال والفحص` (collapsed; its subtitle shows `غير متصل`). When
     expanded it lists: اتصال البلوتوث بالجهاز · التواصل مع المركبة · الفيرموير ·
     تقييم الصحة (محلي) · آخر فحص · تغطية آخر فحص شامل · خط الأساس. Show it collapsed.
5. **Tools** (title `الأدوات`), six primary tools with one-line subtitles:
   - `الفحص الشامل` — كل الأنظمة والأكواد
   - `البيانات الحية` — قراءات ومقاييس مباشرة
   - `المساعد الذكي للمركبة` — اسأل عن حالة مركبتك
   - `مركز الصيانة` — المستحق والقادم
   - `مركز التقارير` — PDF للمشاركة
   - `إدارة الجهاز` — Bluetooth والبروتوكول
   - plus `المزيد من الأدوات` (opens: أنظمة المركبة، الرحلات، خط الأساس، التنبيهات،
     التحليل الذكي للجلسات، المزامنة مع الخادم)
6. **Bottom navigation** (5): `الرئيسية` (active), `الأعطال`, `الصحة`, `السجل`, `الإعدادات`.
   In RTL the first item (الرئيسية) is on the right.

Conditional (not shown in this state, mention in notes only): a warning notice when the
selected car is older than OBD-II support, with action `مسح الاختيار`.

## Problems found in the current screen (fix them)
1. A static welcome banner holds the prime spot; the actual vehicle health (score,
   faults, maintenance, alerts) is below the fold, invisible on open.
2. "Not connected" is said three times (chip, sentence, button).
3. Switch-vehicle is a large unlabeled grey circle; edit-photo is a low-contrast grey
   circle over the photo — both ambiguous.
4. Cards nested in a card (4 bordered boxes inside the vehicle card): every fact has the
   same weight; noisy borders everywhere, one radius on everything.
5. VIN takes prime space though rarely needed; specs are one dot-joined line with mixed
   Arabic/Latin in a confusing order.
6. Dark mode: hero barely separates from the background; flat slate-on-slate cards;
   the white button is the brightest thing on screen.
7. `سجل الصحة` / `سجل التشخيص` partly duplicate the الصحة / السجل tabs (keep them, but
   weigh them accordingly).

## Quality floor
- Text contrast ≥ 4.5:1 (≥ 3:1 for ≥ 24px text and for icons/UI boundaries), in BOTH themes.
- Touch targets ≥ 44×44. Icon-only controls get `aria-label`.
- Never colour alone for status: every tone has an icon and a word.
- Western digits as in the app (129,204, 2011). Arabic type ≥ 13px for body, 12px floor.
- Proper RTL: logical properties, directional icons mirrored, numbers/VIN not mirrored.
- Avoid generated-UI tells: identical cards with the same soft shadow everywhere; one
  radius on everything; gradient washes as decoration; tracked all-caps labels; strings
  joined with ` · `; `→` appended to buttons; emoji. Spend boldness in ONE signature
  element; keep the rest calm and precise.
- Glass/blur, gradients and shadows only where they explain depth or focus.

## Deliverables in your folder
- `index.html`, `light.png`, `dark.png` (both @3x via render.sh)
- `notes.md` in Arabic, concise, with these headings:
  `الاسم` · `الفكرة` · `الألوان` (hex + role, and the colorhunt link of the palette) ·
  `الخطوط` · `التخطيط` · `البطاقات والأزرار` · `الحركة والتفاعل` (each animation:
  trigger, property, duration, easing, reduced-motion fallback) · `أبرز التحسينات` (map to
  the numbered problems above) · `المزايا` · `العيوب` · `الأداء` · `التوافق مع الهوية
  الحالية` (current identity: slate blue #27374D #526D82 #9DB2BF #DDE6ED, fonts Inter +
  Tajawal) · `ملاحظات للتنفيذ في Flutter` (2–4 lines).
- In your final message: the folder path, a 3-line summary, and anything you could not
  do or verify.
