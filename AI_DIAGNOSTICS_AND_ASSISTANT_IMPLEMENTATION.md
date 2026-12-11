# AI Diagnostics and Assistant — Implementation

Scope: `AI_DIAGNOSTICS_AND_ASSISTANT_ENHANCEMENTS.md`. Date: 2026-12-11. Server work and prompts: `AI_DIAGNOSTICS_AND_ASSISTANT_BACKEND_REQUIREMENTS.md`. Tests: `TEST_REPORT.md` Part 15.

## 1. What was there before

| Area | Finding |
|---|---|
| Fault list | One tile per code. The same code from two ECUs was merged into one tile |
| Request to `/analyze/dtc` | Codes only: no status, ECU, vehicle, freeze frame or history |
| Automatic scans | Every change sent a new request; two slow requests could finish in the wrong order |
| Long text | Full AI paragraphs on the tile; details opened expanded |
| Suspected part, next step | Not shown; only raw lists of causes and solutions |
| Analysis failure | Codes stayed, with no guidance |
| Assistant | Text, sections, cards, tests, limits and sources all shown at once |

## 2. Fault cards

One `DiagnosticFaultCard` per **observation** (code + ECU), most severe first: code and name, severity, status, ECU, at most two sentences, at most two causes, suspected component, next step, repair, and when to replace. Everything else is one tap away under «تفاصيل تقنية» or in the details screen.

Used in: fault list, fault details (as the summary), full scan results, and saved scans.

**Content order.** For each field: structured server field → shortened existing server field → built-in guide. If none has evidence, the field stays empty and the next step is a verification.

**Built-in guide** (`DtcComponentGuide`): about 30 families of standard SAE codes in Arabic and English. Manufacturer-specific codes get no invented meaning.

**Rules applied in the app, whatever the server sends:**
- a locally critical fault is never lowered;
- a replacement is never shown without a condition;
- prices, part numbers and unsuitable cleaning advice are removed;
- a code that was not requested, or analysis for another ECU or vehicle, is never shown;
- a safety note is never shortened.

## 3. Related faults

`RelatedFaultsAnalyzer` uses nine documented relations (for example lean mixture with misfire). Appearing together is not enough. The summary is worded as possible, and every card stays.

## 4. Requests

- The request now includes status, ECU, vehicle, freeze frame, fresh readings and history. No VIN or location.
- If the server rejects the extra fields (400/422), the app resends codes only and stops sending them for that session.
- No new request while the evidence is unchanged; simultaneous identical requests share one call; an older answer never replaces a newer one. The user's "analyse again" button always sends.
- Critical alerts still fire locally before any request.

## 5. Assistant

- **Short first.** `AIResponseCondenser` shows at most four sentences or three bullets. The rest, with sections, readings, tests, limits and sources, is under «التفاصيل والأدلة».
- **Never hidden:** safety warnings, and any fault code not already visible. Critical answers open by default.
- **More detail:** asking "بالتفصيل" / "in detail" sends `responseMode: detailed` and shows everything. An «اشرح أكثر» button prepares that question.
- At most one follow-up question is visible. Copy and PDF still use the full answer.

## 6. Before and after

**Fault P0171**

| Before | After |
|---|---|
| System Too Lean (Bank 1) — «يشير هذا الكود إلى أن الخليط فقير في البنك الأول. قد يسبب ذلك ضعفاً في العزم. ويجب الانتباه إلى أمور كثيرة أخرى…» — medium — ECU 7E8 — then four lists to open | **P0171 · خليط الوقود فقير** — تحذير · مخزّن · ECU 7E8. «الخليط فقير في البنك الأول. قد يسبب ذلك ضعفاً في العزم.» **السبب المرجّح:** تسرب هواء؛ حساس MAF. **المكوّن المشتبه به:** خراطيم سحب الهواء، حساس MAF. **الخطوة التالية:** افحص خراطيم السحب. **الاستبدال:** استبدال حساس MAF — فقط بعد أن يؤكد الفحص تلفه. |

**Analysis unavailable**

| Before | After |
|---|---|
| «تعذر جلب تفاصيل هذا الكود من خدمة التحليل.» | Full card from the built-in guide, with «التحليل الذكي غير متاح مؤقتاً — المعروض إرشاد مبدئي.» |

**Assistant** (illustration; the assistant is not on the server yet)

| Before | After |
|---|---|
| Three paragraphs, a table, four sections, sources, tests and three questions, all open | «جهد البطارية 12.5 فولت اليوم، فلا يظهر ما يدعو لتغييرها الآن. اطلب اختبار تحميل إن لاحظت بطئاً في التشغيل.» then «التفاصيل والأدلة» |

## 7. Files

**New:** `lib/models/fault_insight.dart`, `lib/models/dtc_analysis_context.dart`, `lib/services/dtc_analysis_response_mapper.dart`, `lib/services/dtc_component_guide.dart`, `lib/services/related_faults_analyzer.dart`, `lib/services/ai_response_condenser.dart`, `lib/services/concise_text.dart`, `lib/widgets/diagnostic_fault_card.dart`, `lib/widgets/ai_assistant_response_renderer.dart`, and three test files.

**Changed:** `dtc_analysis.dart`, `ai_assistant.dart`, `dtc_analysis_service.dart`, `dtc_classifier.dart`, `app_controller.dart`, `app_controller_monitoring.dart`, `assistant_components.dart`, and the faults, fault details, scanner, saved scan and assistant screens.

**Replaced:** the private `_FaultTile` and `_FieldLine` widgets, by `DiagnosticFaultCard`. All their information is kept.

**Reused:** `POST /api/analyze/dtc`, `DtcAlertClassifier`, `severityToneOf`, `DiagTag`, `DiagNotice`, `DtcCodeBadge`, `MotionExpandable`, `AssistantMarkdown`, notifications and the offline outbox. No dependency, permission or firmware change.

## 8. Limitations

- Whether today's server accepts the extra fields is unknown; the app handles both.
- The built-in guide is general. It does not know specific models.
- The app's language is fixed to Arabic, so the English cards are only seen in tests.
- Some older texts on the fault screens are Arabic only, as before.
- The assistant, history and health prompts take effect only when the backend adds them.
