# Changelog

## [Unreleased] — UI/UX redesign, design system and animations (2026-12-05)

Scope: `UI_UX_REDESIGN_AND_ANIMATION_REQUIREMENTS.md`. Audit: `UI_UX_AUDIT.md`. Details: `UI_UX_IMPROVEMENTS.md`. Standards: `DESIGN_SYSTEM.md`, `ANIMATION_GUIDELINES.md`.

Validation level:
- `flutter analyze` clean;
- `flutter test` 555 passed (526 existing plus 29 new; 4 existing test files adjusted to scroll or to expect the readable dark-mode green, see `TEST_REPORT.md` §27).

**Not yet checked on a phone, the Freematics device or a vehicle.** No firmware change and no new dependency. Bluetooth/OBD communication, the scan service, backend APIs and AI logic are unchanged.

### Added
- **Design tokens** `lib/theme/app_tokens.dart`: spacing, radius, type scale, sizes, elevation, breakpoints. They are exported through `app_colors.dart`.
- **Dark-mode semantic colours** (≥ 4.5:1, tested), `info`/`maintenance`/`accent` tones, and `StatusTone` (colour + icon + label).
- **Animation system** in `app_motion.dart`:
  - duration and curve tokens;
  - `AnimatedNumber`, `AnimatedProgressBar`, `ScoreRing`, `MotionSwitcher`, `MotionExpandable`, `PulseDot`, `ScanPulse`, `SuccessCheck`, shimmer skeletons (`SkeletonList`);
  - optional haptics.
- **One motion policy** (`AppPolicies` in `main.dart`): animations are reduced when the OS setting is on, the new in-app option is on, **or the vehicle is moving** (fresh speed ≥ 5 km/h). Text scale is capped at 1.6×, and very wide screens get a centred 1100 px column.
- Settings: "تقليل الحركة" and "الاهتزاز اللمسي".
- Shared UI:
  - `FriendlyError` (plain-language errors, technical details on demand);
  - `EmptyState.kind` with 10 state presets;
  - `confirmAction`, `confirmDisconnect`, `showFeedback`;
  - `AdaptiveTileGrid`, `ActionTile`;
  - `SeverityTag`, `severityToneOf`.
- Navigation: a side rail at ≥ 840 px; Android back returns to Home from other tabs; re-tapping a tab scrolls it to the top; leaving the scanner during a scan asks first.
- Dashboard status hero with one context-specific action; tappable health/fault/maintenance/alert summary.
- Fault details with progressive disclosure: plain meaning and severity first; collapsible causes, symptoms, steps and solutions; then technical details (ECU state, matching freeze frame, raw service fields).
- Live data: touch selection of the nearest real reading on charts, plus a labelled mean line. The gauge arc glides while the number stays exact.
- Baseline deviation marker; maintenance summary strip; reports grouped into categories; "compare sessions" shortcut from the server history.
- Bluetooth off / permission required / unavailable states with recovery buttons.
- `test/ui_design_system_test.dart` (29 tests).

### Changed
- About 505 literal font sizes and 56 radii in screens and widgets now use tokens. Text below 11 px rose to the readable scale (axis ticks stay at 10 px).
- The theme covers every Material component used. Buttons and icon buttons have 48 px targets and no fixed heights that clipped labels.
- Loading uses skeletons instead of full-screen spinners. Errors show plain language first, with retry.
- Scan progress counts **completed** steps (it no longer shows 100 % while the last step is still running).
- Health, server score, maintenance and baseline indicators animate from the previous real value to the new one. `null` stays "—" or "not declared".
- The assistant's "service not available" text is written for users (no HTTP codes or file names).
- Status chips always carry an icon and text. Connection steps show state icons and screen-reader labels.
- For contrast, light-mode `AppColors.warning` → `#9A6414`, `error` → `#B84A4A`, `success` → `#3A7D5C`. Health status colours were unified.

### Fixed
- Home status pill did nothing on tap; it now opens Device Management.
- History tab spinner could stay forever when loading failed (`AppController.loadHistory`).
- Assistant: retry was never shown; loading older messages jumped to the bottom; the header overflowed at 360 px.
- Trips: the stop button stayed disabled if stopping failed.
- 8 "open details" chevrons pointed backwards in Arabic (`chevron_left` is mirrored in RTL).
- Live charts and sparklines repainted on every controller notification.
- Markdown links were underlined as if tappable; images showed as "!alt"; snake_case words were italicised.
- Destructive actions without confirmation: disconnect, clear BLE log, reset diagnostic session, delete maintenance record from Health.

### Known, not changed
- No English UI yet. There is no localisation layer; it needs an ARB migration.
- The "مؤقت" home page is kept until the user decides.
- Swipe-deleting a notification has no undo.

## [Unreleased] — Firmware 5.2.1: K-Line "BUS INIT" reply fix (2026-12-05)

Found from the first real vehicle log (the user's Golf Mk4, petrol, firmware 5.2.0).

Validation level:
- host tests: library 38 tests / 219 checks, engine 20 tests / 246 checks, 0 failures;
- PlatformIO build succeeded: RAM 53,720 B (16.4 %), Flash 1,524,633 B (48.5 %);
- **not yet flashed or tested on the car.**

### Fixed
- The co-processor answered failed K-Line inits as `BUS INIT: ...ERROR` split over several lines (log excerpt `BUS|INIT:|...ERROR`). 5.2.0 matched only the exact text `BUS INIT`, so it logged `BUS_ERROR`, did not retry, and **never ran the K-Line compatibility pass** (`ATKW0`, `ATST FF`) that exists for VW-style ECUs. Multi-word reply texts are now matched across line breaks (`obdContainsWords` in `utility/obd_detect.h`), in the reply classifier and in the UART link's progress detection.

### Changed
- `FIRMWARE_VERSION` is now `5.2.1`. No BLE command or field changed, and the app needs no update.
- New release images: `firmware_release/telelogger-5.2.1/`. Only `firmware.bin` differs from 5.2.0.
- Expected effect on a car that answers this way: full rounds take longer (each K-Line attempt is retried once, then the compatibility pass runs). A full round with no answering ECU takes about 60 s in simulation.

### Known, not changed
- In the exported log, round `END` entries carry the round's start time, so they sort before that round's `TRY` entries. This is cosmetic.

## [Unreleased] — AI Vehicle Assistant, app side (2026-12-03)

Scope: `AI_VEHICLE_ASSISTANT_REQUIREMENTS.md` — a per-vehicle AI assistant whose answers come from the Backend (Gemini runs on the server only).

Validation level:
- `flutter test` 526 passed (464 existing, unmodified, plus 62 new, all against a **simulated** Backend);
- `flutter analyze` clean.

**The Backend endpoints do not exist yet, so no real Backend integration has been verified.** Every AI feature shows "assistant service not available on the server yet" until the Backend implements `AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md`. Details: `AI_VEHICLE_ASSISTANT_IMPLEMENTATION.md`, `TEST_REPORT.md` Part 3.

### Added
- **Assistant home**, one per registered vehicle:
  - vehicle summary (image, model, health score, current faults, OBD status, live data availability, last scan);
  - dynamic suggested questions (server first, otherwise derived from the vehicle's on-device data, then general fallbacks);
  - new conversation;
  - previous conversations with search, rename, and delete after confirmation.
- **Conversation screen:**
  - multi-turn messages with timestamps;
  - Markdown answers (headings, lists, tables), with correct RTL/LTR for mixed Arabic, English, DTC codes and numbers;
  - answer sections labelled by information kind: vehicle data, confirmed diagnostic, historical, AI interpretation, possible cause, assumption, general knowledge, unavailable;
  - severity, confidence, evidence sufficiency and data age;
  - DTC, sensor and maintenance cards, historical charts, health summary;
  - evidence list that opens the referenced records;
  - allowlisted suggested actions with validation and confirmation;
  - follow-up questions, limitations and recommended tests;
  - copy, share as PDF, regenerate, feedback (helpful, not helpful, incorrect, missing, optional comment);
  - streaming with stages, stop/cancel, retry with the same request id, and every UI state in spec §13.5.
- **Context attachments:**
  - scan sessions, DTCs, freeze frames, current diagnostic report, recorded sensor history, live snapshot (current values, or session min/max/avg), live recordings, maintenance records and plan items, baseline, health score, previous AI analyses, trips, notifications;
  - all shown as removable chips before sending;
  - only IDs, plus compact summaries with sync status for data not yet on the server.
- **"Ask AI Assistant" entry points** in 16 places: dashboard tools, DTC details, faults list, freeze frames, scanner results, health history, session details, live data, sensor details, maintenance centre (screen and per item), baseline, health score, notifications, trip details, reports centre, analysis results.
- **New files:**
  - `lib/models/ai_assistant.dart`, `lib/services/vehicle_assistant_controller.dart`, `lib/services/assistant_context_builder.dart`, `lib/controllers/app_controller_assistant.dart`;
  - `lib/screens/vehicle_assistant_screen.dart`, `lib/screens/assistant_navigation.dart`;
  - `lib/widgets/assistant_components.dart`, `lib/widgets/assistant_markdown.dart`.
- **Tests:** `test/ai_assistant_api_test.dart`, `test/vehicle_assistant_controller_test.dart`, `test/assistant_context_builder_test.dart`, `test/vehicle_assistant_screen_test.dart`.

### Improved / reused (no duplicates)
- **`HealthBackendApi`** extended with the assistant endpoints, reusing its envelope, retries, idempotency and error kinds. Adds:
  - a Server-Sent Events reader with JSON fallback and request abort;
  - HTTPS enforcement and response checks against the requested vehicle/conversation;
  - public `sanitizeUserText()`.
- **Assistant models** are a `part` of `backend_analysis.dart`, so they reuse its tolerant parsers.
- **`VehicleImageCard`** (formerly the private `_VehicleImageCard`) is now public with an optional height. The home screen is unchanged.
- **`AppScope.maybeOf()`** added; `AppController` gained an optional `healthBackendApi` parameter, the `assistant` controller, and `isScanConfirmedOnServer()`.
- **`MaintenanceCenterScreen` and `NotificationsScreen`** gained optional `onAskAssistant` callbacks.
- **Reused:** live snapshots use the existing live data values and send no extra OBD commands; PDF sharing uses the existing report service; navigation reuses `openNotificationLink()`.

### Fixed (found by the new tests before release)
- Phone-width overflows in the user-bubble status row and list titles.
- The answer card needed a `Material` ancestor for list tiles.
- Attachment chips could hide off-screen; they now wrap.

### Backend integration changes
- **New contract `AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md`** — endpoints A1–A15 under `/api/health/vehicles/{v}/assistant/…`, all **New**. Covers schemas, SSE events, idempotency, polling, cancellation, context retrieval, token optimisation, Gemini rules, evidence, action allowlist, prompt-injection prevention, rate limits and an acceptance checklist.
- **No existing endpoint was changed.**

## [Unreleased] — Vehicle protocol detection, firmware 5.2.0 (2026-12-02)

Scope: `Improve_Freematics_Firmware.md` (Golf Mk4 2002 cannot connect; multi-protocol detection).

Validation level:
- firmware compiled;
- host simulation tests (library 33/191, engine 20/246);
- `flutter test` 464 passed, `flutter analyze` clean.

**Not flashed. No hardware or vehicle test.** The Golf Mk4 issue is **not** confirmed fixed. See `TEST_REPORT.md` Part 2 and `PROTOCOL_COMPATIBILITY_MATRIX.md`.

### Firmware — details in `FIRMWARE_MODIFICATIONS.md` Part 2

**Fixed**
- K-Line vehicles could practically never be detected:
  - the first answer was awaited for only 1 s, while a 5-baud init needs about 2.3–3.0 s;
  - probes were retried at once;
  - the co-processor was reset (`ATZ`) on every loop cycle.
- Late replies stayed in the UART buffer and were read as the answer to the next command, which shifted every later reply.
- The automatic search never sent `ATSP 0`, so a protocol stored by an earlier `ATSP` could persist.
- CAN 250k numbering: ATDPN `8` was treated as 11-bit (ELM327 meaning). In the Freematics enum, 8 is 29-bit. Affected the UDS gate.
- MEMS sample counter could wrap during long OBD waits.

**Added**
- Detection engine:
  - cached protocol → automatic search → CAN 11/500, 29/500, 11/250, 29/250 → KWP2000 fast → KWP2000 5-baud → ISO 9141-2 → K-Line compatibility pass;
  - per-protocol timing, validated `0100` replies, bounded rounds with back-off, an immediate round on engine start, and session recovery.
- Persistence of the working protocol and of the manual selection (NVS).
- BLE commands `DET?`, `PROTOS?`, `DETLOG?`, `DETECT`, `DETECT FULL`, `OBDRESET`, `PROTO=`, `PROTOCLR`, `PHINT=`.
- New fields in `STAT?` (`DET`, `PROTO`), `PROTO?` (`SEL`, `CACHED`, `BUS`, `BITS`) and `CAP?` (`CMDS`).
- Detection log (24 entries): time, protocol, pass, request, result, probes, response time, duration, adapter command support, reply excerpt; per round: result, attempts, duration, voltage.
- BLE is answered during detection (link idle callback).
- VAG KW1281 as an experimental manual option, never automatic.
- Library: `COBD::init` options and result report, `COBD::detectProtocol`, `COBD::getProtocol`, `CLink::flushInput`, `utility/obd_detect.h`.
- Version `telelogger 5.2.0` (BLE protocol stays 2).

**Unchanged:**
- all 5.1.0 commands and their formats;
- `COBD::init()` without options (other sketches);
- `config.h`, `platformio.ini`.

Nothing was deleted.

### App
- Connection phases (`lib/models/protocol_detection.dart`). They separate Bluetooth, interface, detecting, protocol detected, ECU connected, unsupported protocol, no ECU response, init failed, and interrupted. **Bluetooth alone is never shown as a vehicle connection.**
- New "الاتصال بالمركبة وكشف البروتوكول" (vehicle connection and protocol detection) card in Device management. It shows:
  - detection progress (step, protocol, init method, time);
  - the detected protocol (bus, CAN bits, PIDs);
  - the failure reason with advice;
  - status rows (selection, stored protocol, last round, failed rounds, next retry, voltage);
  - the manual selector (only protocols the device supports, with a warning for experimental ones);
  - buttons for retry, full detection, reset session and clear stored protocol;
  - the supported-protocol list;
  - log export (copy or PDF).
- `BleObdService`: detection status, catalog and log; polling every 2 s while detection runs or is shown; whitelist for the new commands. `OBDRESET` is no longer counted as an OBD reply.
- `AppController`: connection tools, per-vehicle protocol memory and hint (`PHINT=`), and a sanitized export (no VIN, location or network settings; masked device id).
- The vehicle overview and the diagnostic scanner show the connection phase.
- `diagnostic_scan_service`: CAN 11/29-bit is derived from `BUS`/`BITS`/`DP` text (fixes 29-bit 250k vehicles being treated as 11-bit).
- Tests: `protocol_detection_test` (20), `vehicle_connection_tools_test` (9), `vehicle_connection_card_test` (4).

### Tooling and release files
- `firmware_tests/`: host test harness (real library code plus a simulated co-processor and vehicle).
- `firmware_release/telelogger-5.2.0/` and `firmware_release/telelogger-5.1.0-rollback/`: flash images with SHA-256 sums.

### Documentation
- New: `PROTOCOL_COMPATIBILITY_MATRIX.md`, `PROTOCOL_DETECTION_ANALYSIS.md`, `IMPLEMENTATION_PROGRESS.md`.
- Updated: `FIRMWARE_MODIFICATIONS.md` (Part 2: changes, before/after code, build, install, backup, rollback), `BLUETOOTH_PROTOCOL_SPECIFICATION.md` (§4, §5, §6, §8.2–§8.7, §9, §10), `TEST_REPORT.md` (Part 2), `DEVICE_CAPABILITIES.md` (§2).

### Compatibility
| App | Firmware | Result |
|---|---|---|
| New app | 5.2.0 | Full feature set |
| New app | 5.1.0 | Works; detection tools hidden behind an "update firmware" notice |
| Old app | 5.2.0 | Works; new fields ignored |

## [Unreleased] — Intelligent Vehicle Diagnostics & Health Management (2026-12-01)

Validation level: software tests (unit, widget, simulated device) and a firmware compile. **No physical hardware, vehicle or deployed-backend testing.** See `TEST_REPORT.md`.

### Firmware (`Freematics-master/firmware_v5/telelogger`, `libraries/FreematicsPlus`) — details in `FIRMWARE_MODIFICATIONS.md`

**Fixed**
- The firmware did not compile: `utility/OBD.h` was missing a comma before `PROTO_VAG_KW1281`.
- The `01xx` command returned a fabricated `0` for PIDs that had never been read.
- `01xx` could start a nested OBD transaction from `idleTasks()`. Commands that need the OBD link are now deferred.
- BLE replies longer than MTU−3 were silently truncated. They are now sent as chunked notifications.
- Commands queued before a disconnect survived it. The queue is now drained and the MTU reset on disconnect.
- `CLink_UART::receive` had an `unsigned char` counter that overflowed, and missed a `\r>` prompt split across two reads.

**Added**
- Firmware identity `telelogger 5.1.0` and BLE protocol v2.
- New commands `VER?`, `CAP?`, `STAT?` and `PROTO?`.
- `#tag:` request/response matching.
- Read-only passthrough `OBD`/`OBDH` for modes 01/02/03/05/06/07/09/0A. Modes 04 and 08 are refused.
- Experimental read-only `UDS`: 0x19 01/02 and 0x22, addresses 7E0–7E7 only, 11-bit CAN.

**Changed**
- `DTCCLR` is refused with `ERR:MOVING` while the vehicle is moving.
- The legacy `02` command is unchanged for backward compatibility but documented as not being freeze-frame data.

### App — transport and protocol
- `BleObdService`: priority command queue with request caps, `\r` framing, and tag matching on v2 firmware. Incomplete replies are no longer treated as success.
- `BleObdService`: auto-reconnect with backoff, Bluetooth adapter on/off handling, and last-device memory. Firmware version and capability detection, `STAT?` keep-alive, and a vehicle-link state that is separate from the Bluetooth state. Link statistics.
- Structured error classification (`ObdErrorKind`) with user-facing Arabic messages (`ObdResponseClassifier`).
- **PID catalog** (`obd_pid_catalog.dart`) is now the single source for ~55 Mode 01 PIDs (label, unit, decoder, physical range, polling tier). `ObdParser` delegates to it, and a missing data byte is no longer decoded as `0`.
- **Readiness decoding fixed** to SAE J1979: B low bits mean supported, B high bits mean incomplete, C means available, D means incomplete; EVAP is bit 2; diesel uses its own table. "Not reported" is now distinguished from "no monitors".
- `obd_frames.dart`: headered multi-ECU parsing (CAN 11/29-bit with ISO-TP reassembly, K-Line), per-mode DTC decoding, UDS status decoding and Mode 06 results.

### App — diagnostics and history
- `DiagnosticScanService`: comprehensive read-only scan. It covers:
  - device and vehicle link, protocol
  - ECU discovery, supported PIDs, MIL and readiness
  - stored, pending and permanent DTCs per ECU
  - real freeze frames, VIN with fallback, ECU names
  - odometer (PID A6) and distance and time since clear
  - Mode 06, optional UDS, batched live snapshot, device voltage
  - conservative per-system classification: unsupported systems are never shown as healthy
- A limited legacy path for v1 firmware.
- Freeze frame: the real Mode 02 read on v2 firmware. The v1 behaviour, which overwrote the DTC list with a copy of Mode 03 codes, was removed (data-integrity fix).
- `DiagnosticScanSession` gains:
  - `pendingCodes` and `permanentCodes`
  - `firmwareVersion`
  - `odometerKm` and `odometerSource`
  - `userNotes`
  - `details`, the full scan result
- `DtcRecord` gains lifecycle fields:
  - odometer at first and last detection
  - `reappearanceCount`
  - `manuallyClearedAt` and `returnedAfterClear`
  - `statesSeen`
- New repository method `recordManualClear`, also implemented as the remote `POST /dtcs/clear-events`.
- DTC clear: app-side moving guard, a clearer confirmation dialog, and history kept.
- New-fault, recurring-fault and critical-fault notifications after each scan and analysis.

### App — new modules
- **Live data:** dynamic supported-PID polling with tiers, batched on CAN, every 2 s. Min, max and average, stale detection, favorites, and recording with local storage.
- **Maintenance Center:** plan items with km and time intervals, due, upcoming and overdue states, an estimated date based on actual average daily distance, and an odometer with explicit source. "Serviced" writes into the existing maintenance history.
- **Notifications center:** local rules (generic, labelled safety guards with consecutive-sample confirmation), deduplication, cooldowns, rate limits and preferences. Local versus backend detection is shown, and notifications deep-link to their source.
- **Trip logging:** speed integration with gap handling, idle and run time, coolant, fuel (or a clearly labelled MAF estimate), and completeness rules. Crash-safe recovery.
- **Vehicle Health Baseline:**
  - operating-condition classification
  - Welford aggregates per sensor and condition
  - fault-context exclusion and plausibility filtering
  - completeness tracking and a submit/abort window
  - a clearly labelled local preliminary comparison
  - a backend comparison model
- **Operating condition classifier**, shared by trips and the baseline.
- **Persistence:** the selected vehicle is restored at startup, and each device is associated with its vehicle.
- **PDF reports:** typed reports (quick, comprehensive, DTC, AI, multi-session, health, maintenance, baseline, pre/post repair) with options to include or exclude sections and to mask the VIN or hide the vehicle name. Adds a report ID, device and firmware, odometer source, a summary with coverage, per-ECU DTC states, a systems table that marks untested systems, and freeze-frame values.
- **Dashboard:** vehicle overview (Bluetooth status versus vehicle link, faults, local health, maintenance, notifications, last scan, baseline), a tools hub, and a notifications bell.
- **New screens:**
  - Diagnostic Scanner (progress, results grouped by system, freeze frames, Mode 06, ECUs, step log, save, PDF, guarded clear)
  - Vehicle Systems; Device Management (firmware, capabilities, vehicle link, link statistics, communication log)
  - Live Data (gauges, charts, categories, favorites, stale and unsupported markers, recordings)
  - Maintenance Center; Notifications; Trips; Baseline
  - AI Multi-Session Analysis (filters, DTC search, selection, payload preview, submission, polling and resume, results with possible versus confirmed causes, history)
  - Reports Center (9 report types, options, `PdfPreview` print and share); Sync status (outbox)
- **Health tab:** server health-score card, kept separate from the local estimate.
- **Backend integration:** `HealthBackendApi` (retries, idempotency, in-flight dedupe, typed errors), a persistent outbox (trips, odometer, maintenance plan, capabilities, live recordings, scans whose save failed), baseline submit and fetch, backend notifications pull, server health score, multi-session analysis with bounded polling and a local cache.
- `AppController` no longer throws when an async task finishes after dispose.

### Documentation
- `PROJECT_ANALYSIS.md`, `IMPLEMENTATION_PLAN.md`, `DEVICE_CAPABILITIES.md`, `FIRMWARE_MODIFICATIONS.md`, `BLUETOOTH_PROTOCOL_SPECIFICATION.md`, `BACKEND_API_REQUIREMENTS.md`, `TEST_REPORT.md`, `FEATURE_RECOMMENDATIONS.md`.

### Compatibility
- No breaking changes. The new app works with v1 firmware (legacy mode). Old apps work with the v2 firmware.
- Locally stored JSON stays readable: all new model fields are optional.
- One test fixture was corrected: `test/mil_status_test.dart` encoded the previous, incorrect readiness semantics.
