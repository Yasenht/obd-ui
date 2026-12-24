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

## 9. Server reply (`AI_DIAGNOSTICS_FRONTEND_CHANGES.md`, 2026-12-12)

The backend is **not deployed yet**. Every fallback stays, including the codes-only retry.

| # | Change | Before | Now |
|---|---|---|---|
| 1 | v2 request accepted | Sent since 2026-12-11, with a codes-only retry on 400/422 | Unchanged. The retry stays until deployment |
| 2 | Error envelope `{status:false, messages:[{code,message}]}` | Every error became «تعذر تحليل الأكواد (HTTP n)» | `DtcAnalysisException` now carries `kind`, `code` and `statusCode`. The legacy `{success, message}` body is still read |
| 2 | 503 `ANALYSIS_UNAVAILABLE` / 502 | Generic HTTP text | "Temporarily unavailable" with the server's message (safe, in the request language) or the app's own; retry button; codes and built-in guidance stay |
| 2 | 504 `ANALYSIS_TIMEOUT` | Generic HTTP text | Same as 503, with a "took too long" text |
| 2 | 429 | Generic HTTP text | "Busy, try again shortly" |
| 2 | 400 | Codes-only retry once | Same retry. The validator text is **never shown**: the app shows its own sentence |
| 2 | 413 `PAYLOAD_TOO_LARGE` | Generic HTTP text | Resend without freeze frames, history and live readings, then codes only. Not remembered: the next request sends full evidence again |
| 3 | 503/504 instead of `200 analysis_failed` | `200 analysis_failed` became an error | Both handled: `analysis_failed` with no successful fault (legacy mode) is treated as 503 |
| 3 | `data` without `success` | Would have been read as a failure | `success` is taken from `status` when absent (`analysis_failed` = failure) |
| 4 | `severityPercentage`, `confidence`, `nextAction` `null`; no `safetyNote`; component without `reason`; `severity: unknown` | Already nullable everywhere | No change; covered by tests. `unknown` falls back to the local classification, and a missing next step to a verification from the built-in guide |
| 5 | `[PCBU][0-3]xxx` | Device decoding and text patterns already used `[0-3]`; the analysis service did not check | Invalid codes (`P4000`) are not sent. They come back as `{code, success:false, error:"رمز العطل غير صالح"}`, with no request when every code is invalid. The card says «رمز العطل غير صالح — تحقق من الكود المُدخل.» instead of "temporarily unavailable", and they are not requested again |
| 6 | 24 h cache; `liveReadings` not in the key | The app's own signature already excluded live readings | No change. "Analyse again" still sends, and may get the stored answer within 24 h |
| 7 | Assistant `responseMode` | Sent on A7/A8 (`concise` explicitly, `detailed` for "اشرح بالتفصيل"); not sent on regenerate | The message body is built once and reused by every retry with the same `requestId`, so the bytes match and the server cannot answer 409 `IDEMPOTENCY_KEY_REUSED` |
| 8 | Card `likelyCause`, `suspectedComponent`, `nextAction` | Parsed and shown when present | Kept within 90 / 60 / 130 characters; `nextAction` may also be `{text}`. Cards without them unchanged |
| 9 | Not built on the server | — | Nothing to do |

`responseStyle: "detailed"` gives the same answer as `concise` for now, so no "more detail" button was added to the fault screen.

**Changed files:** `lib/models/dtc_analysis.dart`, `lib/services/dtc_analysis_service.dart`, `lib/services/dtc_analysis_response_mapper.dart`, `lib/models/fault_insight.dart`, `lib/widgets/diagnostic_fault_card.dart`, `lib/models/ai_assistant.dart`, `lib/services/vehicle_assistant_controller.dart`, `lib/controllers/app_controller.dart`, `lib/screens/fault_details_screen.dart`, `lib/screens/vehicle_diagnostic_history_screen.dart`. **Tests:** `test/ai_diagnostics_frontend_changes_test.dart` (new), `test/vehicle_assistant_controller_test.dart`, `test/dtc_fault_insight_test.dart`.

**Remove after deployment** (§15 item 5 of the requirements): the codes-only retry on 400/422 and `_contextRejected` in `DtcAnalysisService`.
