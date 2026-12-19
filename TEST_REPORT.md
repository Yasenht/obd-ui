# Test Report

**Date:** 2026-12-01
**Environment:** macOS, Flutter 3.44.8 / Dart 3.12.2, PlatformIO 6.2.0 with `espressif32@5.2.0`.

**No Freematics device, vehicle or deployed backend was available.** Nothing in this report claims hardware, vehicle or live-backend verification.

> **Part 8 (§43–§48, 2026-12-07)** covers the vehicle catalog expansion, VIN decoding and the new Add Vehicle flow: `flutter analyze lib test tool` clean, `flutter test` **764 passed / 0 failed** (691 + 73 new). NHTSA, Commons and the backend are **mocked**; no phone, vehicle or live-backend run. The catalog content is validated structurally, not against manufacturer documentation.
>
> **Part 6 (§31–§36, 2026-12-06)** covers automatic vehicle monitoring, smart alerts and vehicle image customization: `flutter analyze` clean, `flutter test` **658 passed / 0 failed** (579 existing + 79 new). Device, ECU, backend, OS notifications, camera and gallery are **simulated**; no phone, vehicle or backend run.
>
> **Part 4 (§23–§28, 2026-12-05)** covers the UI/UX redesign and animations: `flutter analyze` clean, `flutter test` **555 passed / 0 failed**.
>
> **Part 2 (§8–§14, 2026-12-02)** covers firmware 5.2.0: vehicle protocol detection and the Golf Mk4 issue (`Improve_Freematics_Firmware.md`). Part 1 (§1–§7) is the earlier 5.1.0 work and is unchanged.

## 1. Summary

| Check | Before this work | After |
|---|---|---|
| `flutter analyze` | No issues | **No issues** |
| `flutter test` | 148 passed | **431 passed, 0 failed** |
| Firmware build (`firmware_v5/telelogger`) | **FAILED** (`OBD.h` syntax error) | **PASS**: RAM 52,224 B (15.9 %), Flash 1,512,337 B (48.1 %) |
| App compile (`flutter build bundle`) | not run | **PASS** (APK packaging blocked by an environment file-permission error, see §6) |
| Physical device tests | not performed | **not performed** |
| Real vehicle tests | not performed | **not performed** |
| Deployed backend tests | not performed | **not performed** (contract tests use mocked HTTP) |

## 2. Test categories

| Category | Meaning in this report | Files (number of tests) |
|---|---|---|
| **Software unit tests** | Pure Dart logic | `obd_protocol_test` (37), `mil_status_test` (8), `ble_protocol_v2_test` (9), `ble_command_whitelist_test` (4), `maintenance_planner_test` (17), `maintenance_plan_store_test` (6), `maintenance_center_controller_test` (9), `local_alert_rules_test` (24), `notification_center_test` (22), `trip_recorder_test` (26), `trip_store_test` (15), `baseline_collector_test` (14), `baseline_models_test` (7), `baseline_store_test` (5), `baseline_controller_test` (5), `pending_submission_queue_test` (15), `multi_session_aggregator_test` (9), `backend_analysis_models_test` (7), plus all pre-existing unit tests |
| **Simulation tests** | Scripted device responses in v2/v1 firmware format, not captured from real hardware | `diagnostic_scan_service_test` (19), `app_controller_v2_test` (3), `vin_registration_test` (2), `live_data_screen_test` v1 flow |
| **Backend contract tests** | `package:http/testing` `MockClient`, checking request shape, envelope, status mapping, retries and idempotency | `health_backend_api_test` (26), `remote_health_repository_test` (11), `vehicle_management_api_test` (17), `dtc_analysis_test` (3) |
| **Widget/UI tests** | 360 px width, Arabic, RTL, no overflow, state rendering | `diagnostic_scanner_screen_test` (7), `live_data_screen_test` (7), `ai_reports_sync_screens_test` (16), `maintenance_center_screen_test` (4), `notifications_screen_test` (5), `trips_screen_test` (3), `baseline_controller_test` (screen smoke), `health_screen_test`, `widget_test` |
| **Firmware compilation tests** | PlatformIO build of the real target | Baseline (fail) → fixed → modified (pass), with warnings checked in modified sources |
| **Physical hardware tests** | — | **none** |
| **Real vehicle tests** | — | **none** |

## 3. Coverage against `improvement.md §21`

The status marks used below are:
- ✅ passed in the stated category
- 🔒 requires hardware, a vehicle or the backend
- ⏳ not tested

### 3.1 Bluetooth communication (§21.1)

| Item | Status | Evidence / note |
|---|---|---|
| Device discovery | 🔒 | Needs a BLE radio. Sorting (likely-Freematics first) is a code review only. |
| Connection | 🔒 | — |
| Connection loss / automatic reconnection | 🔒 | Backoff logic implemented, not executed on hardware |
| Fragmented data handling | ✅ software (framing) / 🔒 real MTU | Parser path covered through the service. Firmware chunking is compile-verified only. |
| Timeout handling | ✅ | Partial reply → `invalidResponse`, no data → `TimeoutException` (code path); scan service maps timeouts per step |
| Invalid response handling | ✅ | `ObdResponseClassifier`, malformed frames in `diagnostic_scan_service_test` |
| Vehicle ignition shutdown | ✅ simulation (`STAT? OBD=0` → scan aborts, no system shown healthy) / 🔒 real | |
| Device restart | 🔒 | |
| App ↔ firmware compatibility | ✅ simulation (v1 legacy path and v2 path) / 🔒 real | |

### 3.2 Diagnostics (§21.2)

| Item | Status |
|---|---|
| Vehicle without faults | ✅ simulation (`43 00` per ECU → `noFaults` only for OBD-covered systems) |
| Multiple faults | ✅ simulation (multi-ECU, multi-mode) |
| New / recurring faults | ✅ unit (repository lifecycle and alert rules) |
| Freeze frame reading | ✅ simulation (real Mode 02 values with trigger DTC); v1 correctly reported as unsupported |
| Pending / permanent DTC | ✅ simulation (07 parsed; 0A `NO DATA` → unsupported) |
| Supported ECU communication | ✅ simulation (CAN 11-bit, 29-bit, K-Line frame parsing) |
| Unsupported ECU handling | ✅ (ABS/SRS/TPMS/EPS → `unsupported`, never green, tested in widget and service tests) |
| Incomplete scan handling | ✅ (partial and failed completeness, legacy partial) |
| Accurate fault classification | ✅ unit (J1979 readiness, DTC states, UDS status bits) / 🔒 vehicle |

### 3.3 Live data (§21.3)

| Item | Status |
|---|---|
| Sensor reading / decoding | ✅ unit (PID catalog with physical-range validation; multi-PID decoding) |
| Real-time updates | ✅ widget (values appear, favourites gauge) |
| Unsupported sensor handling | ✅ (only supported PIDs are polled; "not supported" UI) |
| Invalid readings | ✅ (out-of-range → rejected) |
| Stale data | ✅ widget (marked "قديمة") |
| Concurrent diagnostics + live data | ✅ code path (live polling paused during scans; priority queue) / 🔒 bus timing |
| Performance under many PIDs | 🔒 |

### 3.4 Health, maintenance, notifications (§21.4)

| Item | Status |
|---|---|
| Session saving and retrieval (local) | ✅ |
| Session submission (remote) | ✅ contract (MockClient) / 🔒 deployed backend |
| Separation of vehicles | ✅ (vehicle-keyed stores; live values cleared on switch) |
| Historical comparison / multi-session payload | ✅ unit (aggregator ordering and validation) |
| Maintenance schedule | ✅ (100,000 + 5,000 → 105,000 example) |
| Odometer updates | ✅ unit (source tracking; 0131 never used as the odometer) |
| Notifications | ✅ (dedupe, cooldown, rate limit, consecutive samples) |
| Missing data | ✅ (insufficient-data states throughout) |

### 3.5 Baseline (§21.5)

✅ unit and widget:
- Welford statistics match a naive computation.
- Operating-condition separation.
- Exclusion of data collected during faults.
- Completeness tracking.
- Preliminary comparison only within the same operating condition.
- Remote states: not configured, unavailable, available.

🔒 backend: baseline generation and deviation analysis.

### 3.6 PDF (§21.6)

| Item | Status |
|---|---|
| PDF generation (existing + typed) | ✅ (`report_service_test`; AI and multi-session section builders exercised in screen tests) |
| Arabic rendering / shaping | ✅ unit (`arabic_shaper_test`) / ⏳ visual inspection of new typed sections |
| RTL layout, multi-page, tables | ✅ generation succeeds / ⏳ visual inspection |
| Preview, save, share, print | 🔒 (`PdfPreview` needs a device or simulator) |

### 3.7 Backend integration (§21.7)

✅ contract tests cover:
- envelope parsing
- 404/405/501 → "endpoint unavailable"
- retry on 5xx and 429 with backoff; no retry on 4xx
- the `Idempotency-Key` header
- in-flight deduplication
- timeout mapping
- outbox backoff and failed list

🔒: a deployed backend.

### 3.8 Regression (§21.8)

All 148 pre-existing tests still pass. Two pre-existing tests were updated because their expectations encoded behaviour that this work intentionally corrected:

| Test | Change |
|---|---|
| `mil_status_test.dart` | The old expectations used incorrect readiness semantics (supported bits read as "incomplete"). Replaced by SAE J1979 cases. |
| `widget_test.dart` | Freeze-frame section label changed from "أكواد إطار التجميد (أمر 02)" to "إطار التجميد (Mode 02)". |

## 4. Unverified functionality

- **All BLE behaviour on real radios:** MTU 247 negotiation, iOS MTU, notification bursts, reconnect after ESP32 restart.
- **Co-processor responses to `ATH1`, `ATDPN`/`ATDP`, multi-PID requests, and `ATSH` with UDS.** The app has fallbacks for each.
- **Mode 06, Mode 0A, freeze-frame PID support and ECU names (090A)** on real vehicles.
- **UDS 0x19 acceptance** by real ECUs in the default session.
- **Deferral latency** of firmware commands while driving.
- **All new backend endpoints:** none are deployed. In addition, the current `POST /scans` rejects the new session modes (see `BACKEND_API_REQUIREMENTS.md §12`).
- **Visual review** of the new PDF sections and the new screens on a real device.

## 5. Known issues

- **Duplicate screens** (history and health views, Home's temporary layout) still exist. Consolidation needs approval; see `PROJECT_ANALYSIS.md §7`.
- **Legacy firmware (v1) is limited:** the DTC list comes from the device cache (6 codes, one ECU), with no pending or permanent codes and no readiness.
- **Live polling** shares the OBD bus with the firmware's own 8-PID polling loop.
- **Pushed temporary Home page:** its `MainShell.maybeOf` tab switch is a no-op. This is pre-existing.

## 6. App build

| Command | Result |
|---|---|
| `flutter build bundle --debug` (full Dart compile of `lib/main.dart` and all screens to kernel) | **PASS** (`kernel_blob.bin` generated) |
| `flutter build apk --debug` | **FAILED in this environment at Gradle resource packaging**: `ic_launcher.png … Operation not permitted` while copying into `build/app/intermediates`. This is a filesystem permission issue in the sandboxed build environment, not a Dart or Kotlin compile error. Re-run locally; if it persists, check the extended attributes/permissions of `android/app/src/main/res/mipmap-*` and `build/`. |
| iOS / macOS builds | Not attempted (CocoaPods not installed on this machine). |

## 7. Tests that require external resources

| Requires | Tests |
|---|---|
| **Physical Freematics ONE+ (no vehicle)** | Flash v5.1.0 (after backup), `VER?`/`CAP?`/`STAT?`, chunked `CAP?` reply at MTU 23 and at 247, tag matching, reconnect after `RESET`, `OBD 04` → `ERR:DENIED`, standby/wake behaviour |
| **Real vehicle** | Comprehensive scan on a CAN 11-bit, a CAN 29-bit and a K-Line vehicle; DTC states versus a reference scan tool; freeze frame values; readiness; Mode 06; UDS on an ECU at 7E0; `DTCCLR` blocked while moving; live data rates and bus load; trip distance versus the odometer |
| **Backend implementation** | Every N-endpoint plus H3/H8/H9/H10 modifications; multi-session analysis quality; health score; baseline generation; notifications; authentication |

---

# Part 2 — Firmware 5.2.0: vehicle protocol detection (2026-12-02)

**Environment:**
- macOS; Flutter 3.44.8, Dart 3.12.2.
- PlatformIO Core 6.2.0 with `espressif32@5.2.0`.
- Host C++: Apple clang 21.0.0.

**No Freematics device and no vehicle (including the Golf Mk4) were available.** All results below come from compilation, host simulation, or Flutter tests with a scripted device.

## 8. Executed, passed and failed tests

| Suite | Category | Tests | Checks | Passed | Failed |
|---|---|---|---|---|---|
| `firmware_tests/obd_tests.cpp`: real `FreematicsOBD.cpp` against a simulated co-processor and vehicle | Simulation (host) | 33 | 191 | 33 | 0 |
| `firmware_tests/engine_tests.cpp`: detection engine and BLE commands extracted verbatim from `telelogger.ino` | Simulation (host) | 20 | 246 | 20 | 0 |
| `test/protocol_detection_test.dart`: parsers, connection phases, bus derivation, report | Unit | 20 | — | 20 | 0 |
| `test/vehicle_connection_tools_test.dart`: service and controller with a scripted 5.2.0 / 5.1.0 device | Simulation (app) | 9 | — | 9 | 0 |
| `test/vehicle_connection_card_test.dart`: connection card at 360 px, Arabic, RTL | Widget | 4 | — | 4 | 0 |
| Whole Flutter suite (`flutter test`) | All | **464** | — | **464** | **0** |
| `flutter analyze` | Static analysis | — | — | No issues | — |
| Firmware build, 5.2.0 | Compilation | 1 | — | SUCCESS | — |
| Firmware build, 5.1.0 rollback image (commit `3b60431`) | Compilation | 1 | — | SUCCESS | — |

Commands:
```bash
sh firmware_tests/run_tests.sh
flutter analyze
flutter test
pio run -d Freematics-master/firmware_v5/telelogger -c <pinned copy of platformio.ini>
```

Failures found and fixed during development (all were test or design errors; none remain):
- the engine's BLE gap check measured a manual clock jump;
- the `PIDS` count was wrong because the library presets the PID map → replaced by `PID00`;
- a log reply field was too short (24 → 32 characters);
- 5.1.0-style `obd.init()` recovery would not reset an `ATSP` stored in the co-processor → recovery now uses the automatic search with `ATSP 0`;
- caching the ATDPN number after an automatic search could store the wrong CAN 250k variant → the id is derived from the `ATDP` text;
- in app tests, two wrong expectations (P=0 is the automatic search; `BE3EB811` has 17 bits set).

## 9. Firmware compilation results

| Build | RAM | Flash | `firmware.bin` SHA-256 |
|---|---|---|---|
| 5.1.0 (rollback, commit `3b60431`) | 52,224 B (15.9 %) | 1,512,497 B (48.1 %) | `ff09c5a1bb322449c478e1d3922e1dffab632d8b8c7e846eb1e3703aa499e9c9` |
| **5.2.0** | **53,720 B (16.4 %)** | **1,524,429 B (48.5 %)** | `40403f1b0fd1ed7b0dbabd01d92035b3ccca504337deba0aec0cbe6bbd450309` |

Images and `SHA256SUMS`: `firmware_release/telelogger-5.2.0/` and `firmware_release/telelogger-5.1.0-rollback/`. Board `esp-wrover-kit`, `huge_app.csv`, `espressif32@5.2.0`. **Not flashed.**

## 10. Protocol detection test results (simulation)

The simulated vehicle answers like an ISO 9141-2 / KWP2000 / CAN ECU:
- 5-baud first answer after 2.6 s, fast init 250 ms, CAN 40 ms.
- The simulated co-processor implements ELM-style `ATZ`, `ATSP`, `ATDPN`, `ATDP`, `ATKW0`, `ATST`, the `SEARCHING...` and `BUS INIT` texts, and the error texts.

**Nothing here was measured on hardware.**

| Scenario | Test | Result |
|---|---|---|
| 5-baud K-Line ECU with the 5.1.0 1 s probe | `legacy_init_fails_on_5baud_kline_without_progress_text` | Fails, which reproduces the defect |
| Same ECU with the 5.2.0 6 s probe | `new_init_connects_5baud_kline_without_progress_text` | Connects |
| Golf-like ISO 9141-2 car, automatic search does not reach K-Line | `detect_golf_like_iso9141_when_auto_search_skips_kline`, `golf_like_kline_car_found_by_first_full_round` | Found in the first full round (5 s after the failed boot round). Cached in NVS. BLE serviced 926 times, longest gap 70 ms. |
| Non-standard K-Line key bytes | `detect_kline_compat_pass_for_nonstandard_keywords` | Found by the `KCOMPAT` pass (`ATKW0`) |
| CAN vehicle that worked with 5.1.0 | `legacy_init_unchanged_for_can_vehicle`, `boot_round_on_can_vehicle_connects_and_remembers_protocol` | Unchanged; boot round 695 ms, one attempt |
| Next boot | `next_boot_uses_remembered_protocol_first`, `detect_uses_cached_protocol_first` | One `CACHED` attempt |
| Ignition off | `detect_ignition_off_is_bounded_and_reports_reason`, `schedule_short_rounds_and_full_round_backoff` | Full round 59.7 s, reason `TIMEOUT`; back-off 60/120/240/300 s; short rounds every 5 s |
| Engine start | `engine_start_triggers_round_at_once` | Round starts at once on a voltage rise |
| Wrong manual protocol | `detect_manual_wrong_protocol_fails_cleanly`, `manual_selection_rounds_try_only_that_protocol` | Fails with a reason; only that protocol is tried; no loop |
| Manual selection validation | `manual_selection_validation_and_persistence` | J1850 → `ERR:UNSUPPORTED`; bad format → `ERR:FORMAT`; stored in NVS |
| Selection change, `OFF` during a round | `selection_change_aborts_running_round_and_restarts`, `device_off_command_aborts_round`, `detect_round_can_be_aborted` | Round aborted (`ABORTED`), restarted as appropriate |
| Delayed or stale reply | `stale_reply_is_flushed_before_next_init`, `readpid_ignores_late_reply_of_previous_request` | Not misread |
| Invalid, checksum and bus errors | `invalid_and_checksum_replies`, `bus_init_error_recognised_after_progress_text`, `classify_known_error_texts` | `INVALID` / `DATA_ERROR` / `BUS_INIT` reported |
| Protocol not accepted / co-processor dead | `protocol_rejected_by_coprocessor`, `detect_coprocessor_not_answering_aborts_round`, `co_processor_not_answering` | `PROTO_REJECTED` / `NO_ADAPTER`, round stops at once |
| Session loss | `recovery_same_protocol_then_automatic_search`, `recovery_fails_when_ignition_off` (9.8 s), `recovery_with_manual_selection_keeps_it` | Same protocol, then automatic search; then "ECU OFF" |
| BLE commands | `reset_and_detect_commands`, `clear_and_hint_commands`, `det_status_reply`, `protos_reply_lists_only_supported_protocols` (280 B), `detlog_pages_cover_the_whole_ring_buffer` (24 entries, 8 pages) | Replies as specified in `BLUETOOTH_PROTOCOL_SPECIFICATION.md` §8.7 |
| CAN 250k numbering | `protocol_from_description_is_numbering_independent`, `can_bits_from_description` | 8/9 identified from the `ATDP` text |
| App: Bluetooth ≠ vehicle | `Bluetooth alone is never a vehicle connection`, `Bluetooth connected is not vehicle connected` | Never "connected to the vehicle" without ECU confirmation |
| App: tools | `retry, full detection, reset and clear map to device commands`, `manual selection accepts only protocols the device lists`, card widget tests | Correct commands; errors shown |
| App: export | `exported log has no VIN and a masked device id`, `contains the logged fields and no personal data` | Report has all fields, no VIN or location, masked id |

## 11. Regression test results

- **Flutter:** all 431 tests that existed before this phase still pass, unmodified (464 total with the 33 new ones). This covers the existing DTC, freeze-frame, live-data, VIN, vehicle-information, scan and BLE protocol tests.
- **Firmware commands:** every 5.1.0 command is still dispatched unchanged; only reply fields were added (`STAT?`, `PROTO?`, `CAP?`). The app's existing BLE tests (`ble_protocol_v2_test`, `ble_command_whitelist_test`) pass.
- **CAN vehicles:** simulation only (see §10). **A regression test on a real vehicle that worked with 5.1.0 is still required** (§13, R2).

## 12. Tests requiring physical hardware (ONE+ Model B, no vehicle)

| # | Test | Expected |
|---|---|---|
| H1 | Back up the flash (`FIRMWARE_MODIFICATIONS.md` §49), flash 5.2.0 (§50), check `VER?` / `CAP?` | `FW=telelogger 5.2.0`; `CMDS` lists `DET?` … `PHINT=` |
| H2 | `DET?`, `PROTOS?`, `DETLOG?` over BLE; MTU 23 and 247 | Complete replies; `DETLOG?` paging |
| H3 | `ATKW0`, `ATST FF`, `ATSP 0`, `ATSP 10`, `ATDP`, `ATDPN` acceptance by the co-processor | Read from `DETLOG?` `X=` and `RES` (`OK` vs `?`). Record the results in `PROTOCOL_COMPATIBILITY_MATRIX.md`. |
| H4 | App responsiveness during a full round with no vehicle | `DET?` answers within about 1 s; the card shows progress |
| H5 | `OFF` / `ON`, `RESET`, power loss during a round | Round aborted; no stuck state; detection resumes |
| H6 | Rollback: flash the 5.1.0 rollback image, then the backup | Device returns to its previous state |

**Hardware results so far (2026-12-05, the user's ONE+, USB power, no vehicle):**

| # | Result | Evidence |
|---|---|---|
| H1 | **Partly done.** Backup skipped at the user's request (they hold one elsewhere). 5.2.0 flashed at 115200 baud, all four parts hash-verified. Boot log checked over serial. `VER?` / `CAP?` over BLE **not yet checked**. | Boot log: `CPU:160MHz FLASH:16MB`, `[DET] selection:0 last:0`, `[DET] round 1 (BOOT) … UNABLE`, `OBD:NO`, then `[DET] round 2 (FULL), 8 candidate(s)`: CAN 11/29 at 500/250 `NO_DATA`, KWP fast and 5-baud `BUS_ERROR`. With no vehicle, the device does **not** report a connection, as specified. |
| H2–H6 | Not run yet | — |

Also seen in the boot log, not caused by 5.2.0: `NO SD CARD`, `NO SIM CARD`, and two `[E] … GAP_EVT, event 4/6` lines from `ble_spp_server.c`. Those two are advertising-setup events that the BLE code logs at error level; they are not failures.

**First vehicle log (2026-12-05, exported from the app; the user's Golf Mk4, petrol; 12.8–13.0 V, so the engine was most likely off):**

- App and device: firmware `telelogger 5.2.0`, BLE v2, MTU 247. The app reads and exports the detection log (H2 partly confirmed).
- 15 failed rounds. `AUTO`: `UNABLE TO CONNECT` (2.5 s). CAN 11/29 at 500/250: `NO DATA` (64 ms each), as expected for a car without CAN diagnostics. KWP fast (128 ms), KWP 5-baud and ISO 9141-2 (2162 ms each): reply `BUS|INIT:|...ERROR`, logged as `BUS_ERROR`.
- Manual `VAG KW1281`: `ATSP 10` answered `?`, so `PROTO_REJECTED` in 13 ms. **The co-processor does not implement KW1281.**
- The stored selection stayed at KW1281 (manual) after the rejection, as designed. The user must press "Clear stored protocol" to return to automatic detection.
- **Firmware bug found:** the excerpt shows line breaks between `BUS`, `INIT:` and `...ERROR`. `obdClassifyReply()` only matches the exact text `BUS INIT`, and the UART link only records progress when `...` arrives before the prompt. So this reply is classified `BUS_ERROR` instead of `BUS_INIT`. `obdKlineEvidence()` is never true, so **the K-Line compatibility pass (`KCOMPAT`, `ATKW0`/`ATST`) never ran**: each full round had 8 attempts and no `KCOMPAT` entry. **Fixed in 5.2.1** (`FIRMWARE_MODIFICATIONS.md` §54): host tests now library 38 / 219 checks and engine 20 / 246 checks, 0 failures, and the build succeeded. 5.2.1 is **not yet flashed or tested on the car**.
- Minor: in the exported log, `END` entries carry timestamps earlier than the `TRY` entries of the same round. Not yet investigated.

**Second vehicle log (2026-12-05, same Golf Mk4 petrol, firmware 5.2.1, selection AUTO, 12.7–12.9 V, so the engine was not running):**

- The 5.2.1 fix works as intended. The K-Line attempts are now `BUS_INIT` with 2 probes each, and the full round ran the compatibility pass: `KCOMPAT` on KWP 5-baud and ISO 9141-2, 10 attempts in 45.9 s.
- **H3 answered:** on both `KCOMPAT` attempts `adapter-cmds ok/rejected=0/3` (bit mask), so the co-processor **rejects both `ATKW0` and `ATST FF`**. With the first log, it also rejects `ATSP 10` (KW1281). It accepts `ATSP 0`.
- Every K-Line init still answered `BUS INIT: ...ERROR`: fast init after 128 ms, 5-baud after 2162 ms. CAN: `NO DATA`. `AUTO`: `UNABLE TO CONNECT`.
- **Result R1: not connected.** The firmware has no further option: the co-processor offers no keyword-tolerant init and no KW1281. Two causes remain, and the data cannot separate them:
  - (a) nothing answers on the car's K-Line, for example an interrupted line or an aftermarket radio pulling it low;
  - (b) the ECU answers in a way this co-processor cannot accept.
- **Next physical checks:**
  - try a generic ELM327 adapter and app on the same car: if it connects, (b); if not, (a);
  - pin 7 against pin 4 with the ignition ON should read about battery voltage;
  - try the ONE+ on a CAN vehicle (2008 or newer) to confirm the device itself (R2).

## 13. Tests requiring real vehicles

**R1 — VW Golf Mk4 2002 (priority).** Follow these steps and export the detection log at the end:

1. Note the engine code (sticker in the boot or the service book), petrol or diesel, market, and whether an aftermarket radio is fitted.
2. Check the OBD connector:
   - pin 16 has battery voltage and pins 4/5 are ground;
   - with the ignition ON, pin 7 (K-Line) against pin 4 normally idles near battery voltage. 0 V or a floating reading suggests an interrupted K-Line (check the radio harness).
   - If available, confirm with a known-good generic scan tool.
3. Plug in the ONE+ (5.2.0) and connect the app. Ignition ON, engine off. Wait for the boot round, then the first full round (about 5 s later).
   - Expected: the card shows "Detecting" with the protocol being tried, then "Connected to the vehicle control unit" or a reason.
4. If it is not connected after about 70 s, press "Full detection" and wait for it to finish (about 60 s).
5. Start the engine. A round should run at once (voltage rise).
6. Export the detection log (Device management → "Export detection log" → copy or PDF). Interpret it with `PROTOCOL_DETECTION_ANALYSIS.md` §10.5.
7. If K-Line attempts show `BUS_INIT` or `DATA_ERROR` but no protocol works, select "VAG KW1281 (experimental)", confirm, and export the log again. Then return to automatic detection.
8. If connected: read DTCs, live data and VIN in the app. Switch the ignition off and on, and check the cached protocol connects in one attempt (`DETLOG?` shows `CACHED`).
9. Report: the protocol found (or the reasons), the round duration, and whether DTC, live data and VIN work.

**Acceptance for the Golf:**
- *Generic-OBD variant:* the vehicle is shown as connected only after a valid `0100` reply, DTC and live data work, and a reconnect after an ignition cycle succeeds.
- *Otherwise:* the log identifies the cause (no K-Line, or KW1281-only ECU). **Until this is done, the Golf issue is not considered resolved.**

**R2–R11 — protocol and recovery matrix.**

| # | Vehicle | Checks |
|---|---|---|
| R2 | CAN 11/500 vehicle that worked with 5.1.0 (regression) | Boot connects (`AUTO` then `CACHED`); DTC, freeze frame, live data, VIN, vehicle information and scan unchanged; `UDS 7E0 1902FF` allowed |
| R3 | CAN 29/500 vehicle | `BITS=29`; UDS refused with `ERR:PROTOCOL` |
| R4 | CAN 11/250 or 29/250 vehicle | Correct id (9 / 8) and `BITS` |
| R5 | ISO 9141-2 vehicle (pre-2004 Asian or European) | Found by a full round; cached; reconnect in one attempt |
| R6 | KWP2000 5-baud vehicle | Same |
| R7 | KWP2000 fast-init vehicle | Same |
| R8 | Manual selection: correct protocol, then a wrong one | Correct → connects; wrong → reason shown, no loop; "Clear stored protocol" returns to automatic |
| R9 | Ignition off during a session, then on | "ECU OFF" / standby; reconnect when the ignition is on again |
| R10 | BLE disconnect and reconnect during a round | Round continues; the app shows the right phase after reconnecting |
| R11 | 30 min drive with live data | No session drop; no detection rounds while connected |

## 14. Unverified protocols and remaining issues

- **Unverified, all of them:** automatic search, CAN 11/500, 29/500, 11/250, 29/250, KWP2000 fast, KWP2000 5-baud, ISO 9141-2 and VAG KW1281 (experimental) are implemented but not hardware-verified. J1850 PWM/VPW are not supported by the hardware. See `PROTOCOL_COMPATIBILITY_MATRIX.md`.
- **Co-processor unknowns:** `ATKW0`/`ATST`/`ATIIA` support, KW1281 behaviour and the automatic-search order.
- **Behaviour:**
  - A full round on a silent K-Line vehicle takes about 60 s; OBD-dependent BLE commands wait during it.
  - The detection log is RAM-only (24 entries).
- **Not tested:**
  - the PDF/share sheet of the log export on a phone;
  - an APK build (left to the user's own terminal, see Part 1 §6).
- **The Golf Mk4 issue is not confirmed fixed.**

---

# Part 3 — AI Vehicle Assistant, app side (2026-12-03)

Scope: `AI_VEHICLE_ASSISTANT_REQUIREMENTS.md`. Implementation: `AI_VEHICLE_ASSISTANT_IMPLEMENTATION.md`. Backend contract: `AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md`.

> **All Backend responses in these tests are simulated** (`package:http/testing.dart` `MockClient`) and are clearly labelled as such in each test file. They prove the app follows the documented contract. They do **not** prove a real Backend works: the assistant endpoints are not deployed, and **no real Backend integration has been verified**.

## 15. Executed, passed and failed tests

| Run | Executed | Passed | Failed |
|---|---|---|---|
| `flutter analyze` | whole project | No issues | — |
| `flutter test` (full suite) | 526 | 526 | 0 |
| of which pre-existing tests (unmodified) | 464 | 464 | 0 |
| of which new assistant tests | 62 | 62 | 0 |

New tests by file:

| File | Tests | Covers |
|---|---|---|
| `test/ai_assistant_api_test.dart` | 19 | API contract (§17 of this part) |
| `test/vehicle_assistant_controller_test.dart` | 18 | Conversation, streaming, recovery, isolation |
| `test/assistant_context_builder_test.dart` | 15 | Live snapshots, references, sync status, local suggestions, Markdown |
| `test/vehicle_assistant_screen_test.dart` | 10 | UI states, RTL/English, rendering, actions, navigation |

Problems the new tests found during development, all fixed before this report:
- two `RenderFlex` overflows at 360 px (user-bubble status row, list-block titles);
- a missing `Material` ancestor for list tiles inside the answer card;
- attachment chips hidden off-screen (now wrapped and all visible);
- a test-only hang (awaiting a stream close inside the fake-async zone).

## 16. Mock integration test results (by spec §20 category)

| Spec §20 item | Test(s) | Result |
|---|---|---|
| **Conversations** | | |
| Creating conversations | controller "creates the conversation, streams, and keeps one copy of each message"; API "create: vehicle-scoped path, idempotency key, body" | Passed |
| Sending messages / receiving responses | same; "events arrive in order…" | Passed |
| Continuing / retrieving history | "open, regenerate (replaces the answer)…" (A3 + A6, oldest-first display) | Passed |
| Retrying failed requests | "a failure before the server received it can be retried with the same id"; "poll timeout leaves a failed answer that can be retried" | Passed |
| Regenerating responses | "open, regenerate… and failed regenerate restores" | Passed |
| Cancelling requests | "cancel stops the stream, keeps partial text, notifies the server"; widget "streaming shows partial text and the stop button cancels" | Passed |
| Displaying errors | API 401/403/404/429; widget backend-unavailable state | Passed |
| Submitting feedback | "feedback is optimistic and reverted on failure"; widget feedback in the conversation test | Passed |
| **Vehicle context** | | |
| Correct vehicle ID | API path and body checks; widget "conversation…" (`vehicleId` in the body) | Passed |
| Cross-vehicle leakage, wrong-conversation replies | "a reply that belongs to another vehicle is never shown"; API "another vehicle in the list is rejected", "a reply for another vehicle…", "foreign vehicle aborts"; "a request can never carry another vehicle attachment" | Passed |
| Switching vehicles | "switching vehicle mid-stream drops late events and all state"; widget "AppController switches the assistant with the active vehicle" | Passed |
| Vehicles without diagnostic or sensor history | "a vehicle without data gets only general questions"; sensor history `null` without readings; widget home "overview without invented values" | Passed |
| Missing data / historical data | "nothing fresh → no snapshot"; "sensor history gives statistics…" | Passed |
| Unsynchronised records | "sessions: id only when confirmed…"; "recording attachment…"; API `localRecords` with `syncStatus` | Passed |
| Unauthorised vehicle references | "attachments of another vehicle are refused"; "records of unregistered identities are refused"; action/evidence ownership checks | Passed |
| **Live data** | | |
| Attaching snapshots / submitting live data | context "stale readings are excluded…"; API `liveData` body | Passed |
| Reading timestamps | `sampledAt` equals the live value timestamp | Passed |
| Bluetooth disconnection | widget: live-unavailable notice, `liveData.available=false` with reason; "a live snapshot never sends an OBD command" | Passed |
| Unsupported sensors / incomplete data | only sensors present and selected are sent; stale keys listed in `excludedStale` | Passed |
| Stale readings | "nothing fresh → no snapshot" | Passed |
| Existing live-data functionality preserved | `live_data_screen_test.dart` unchanged and passing | Passed |
| No diagnostic communication conflicts | snapshot built from existing values; no BLE command sent | Passed |
| **Backend API** | | |
| Success, connection failure, timeout | controller offline test; idle-stream and poll timeouts | Passed |
| Invalid responses | `CONTEXT_MISMATCH`; invalid stream event handling | Passed |
| Unauthorised | 403 not retried | Passed |
| Rate limiting | 429 + `Retry-After` 3 s honoured | Passed |
| Streaming interruptions | "a stream that ends without done…"; controller recovery | Passed |
| Duplicate requests | same `Idempotency-Key` on recovery and retry; no duplicate messages | Passed |
| Request cancellation | API "cancelling the subscription cancels the HTTP body stream" | Passed |
| Backend unavailability | 404 → `endpointUnavailable`; stream 404 → JSON fallback | Passed |
| Invalid evidence references | widget "allowlist, parameters and vehicle ownership" (source block reasons) | Passed |
| Unsupported suggested actions | same; widget "unsupported action — not executed" | Passed |
| **User interface** | | |
| Arabic rendering, RTL | widget conversation test; Markdown RTL test | Passed |
| English rendering | "English UI and LTR answer" | Passed |
| Markdown, tables | Markdown test; conversation test (`Table`) | Passed |
| Evidence, DTC cards, sensor cards, suggested actions | conversation test | Passed |
| Navigation to referenced records | conversation test (sensor evidence → chart sheet; action → baseline screen) | Passed |
| Long conversations and responses | "long conversation renders with "load older" and no overflow" | Passed |
| Loading/error states, vehicle switching | home and not-selected tests; controller switching | Passed |

## 17. API contract test results

The simulated server checks each request the app sends: method, path (`/api/health/vehicles/vehicle%3Aveh-1/assistant/...`), `Idempotency-Key`, `Authorization`, `Accept: text/event-stream`, query (`limit`, `offset`, `q`, `language`) and the body (`vehicleId`, `context.*` ids, `localRecords` with `source`/`collectedAt`/`syncStatus`, `liveData`). All 19 API tests passed; they match `AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md` §6–§8.

## 18. Regression test results

All 464 pre-existing tests pass unmodified. They cover Bluetooth communication, OBD diagnostics, DTC analysis, live data, health history, maintenance, baseline, health score, historical AI analysis, PDF reports, vehicle management and the existing Backend integrations.

Assistant hooks added to existing screens are optional or appear only for the active registered vehicle. Screens built without `AppScope` behave as before.

## 19. Actual Backend integration results

**None.** The endpoints A1–A15 do not exist on the Backend. No request was sent to a real server.

## 20. Unverified functionality and known issues

- Every AI answer, streaming, history, rename/delete, feedback, server suggestions and cancellation on a real Backend — **Requires Backend Implementation**, then integration testing.
- Behaviour behind a real proxy (SSE buffering, idle timeouts on Render) — not tested.
- Live snapshots with a real Freematics ONE+ and vehicle — not tested here (the logic is tested with values injected through the existing live-data model).
- PDF share of an answer on a phone, and copy/share platform sheets — not exercised in tests.
- The English UI is implemented and tested, but the app locale is fixed to Arabic (existing app setting).
- No APK build was run (left to the user's terminal).

## 21. Tests requiring Backend implementation

- **End-to-end Q&A** against A1/A7/A8/A13: answers contain only this vehicle's evidence; evidence ids open the right records.
- **Idempotent replay and recovery:** kill the connection mid-stream and check the recovered answer has no duplicates.
- **Cancellation (A14)** and request status retention.
- **Search (A2 `q`), rename, delete, feedback storage.**
- **Prompt-injection set:** instructions placed in notes, titles and comments must not change behaviour.
- **Rate limits** with `Retry-After`.
- **Authorisation:** a foreign vehicle, conversation, message or request returns 403/404.

## 22. Tests requiring physical vehicle data

- **Live snapshot:** while connected to a running vehicle, confirm the readings, timestamps, operating condition (idle, cruise, …) and stale exclusion against the live data screen.
- **Session summary** (min/max/avg) over a drive; recorded-period attachment after "stop recording".
- **Assistant answers** that use real DTC/freeze-frame/maintenance history, checked by a technician for accuracy and safety wording.

---

# Part 4 — UI/UX redesign and animations (2026-12-05)

Scope: `UI_UX_REDESIGN_AND_ANIMATION_REQUIREMENTS.md`. Audit: `UI_UX_AUDIT.md`. Changes: `UI_UX_IMPROVEMENTS.md`. Standards: `DESIGN_SYSTEM.md`, `ANIMATION_GUIDELINES.md`.

> Everything in this part ran on macOS in the Flutter test environment (widget tests render with a test font and a virtual screen). **No phone, Freematics device, vehicle or deployed backend was used.** Nothing here claims on-device frame rates, battery figures or real-vehicle behaviour.

## 23. Executed, passed and failed tests

| Run | Before this work | After |
|---|---|---|
| `flutter analyze` | No issues | **No issues** |
| `flutter test` (full suite) | 526 passed, 0 failed | **555 passed, 0 failed** |
| of which pre-existing tests | 526 | 526 passed (4 test files adjusted, see §27) |
| of which new UI/UX tests | — | **29 passed** (`test/ui_design_system_test.dart`) |
| `dart format` on changed UI files | — | applied |
| APK / Gradle build | not run (left to the user, see the memory note on Gradle daemons) | not run |

Failures found while developing, all fixed before this report:

| Found by | Problem | Fix |
|---|---|---|
| Existing assistant tests (×4) | 23 px `RenderFlex` overflow in the answer header at 360 px once the timestamp grew to 11 px | Name and timestamp are both flexible with ellipsis |
| Existing scanner, faults, maintenance, sync, AI-analysis and baseline tests | Items below the first viewport were never built (lazy lists), because the larger minimum text size made content taller | Faults/maintenance empty states made compact; tests scroll to the item (§27) |
| Existing scanner colour test (dark) | Expected the light green in dark mode | The test now expects the theme's readable green (§27) |
| New contrast test | Light-mode `warning #A8701F` measured **4.2:1** on white | Darkened to `#9A6414` (5.0:1) |
| New pulse test | Asserted `hasScheduledFrame`, which other widgets also trigger | Asserts the active-ticker count instead; a probe confirmed the component stops correctly |

## 24. UI/UX test results (new tests, `test/ui_design_system_test.dart`)

| Area (spec §18) | Test | Result |
|---|---|---|
| Colours / dark mode / accessibility | Semantic colours (success, warning, error, info, maintenance, text) ≥ 4.5:1 on the card, light **and** dark | ✅ |
| Colours | `readable()` swaps semantic colours in dark mode only | ✅ |
| Accessibility | Every `StatusTone` has an icon and a text label | ✅ |
| Typography | Body/label styles ≥ 11 px; scale values | ✅ |
| Diagnostic data | `severityToneOf` never invents a severity without data | ✅ |
| Error states | `FriendlyError`: Arabic sentences pass through; technical text → plain language with details kept | ✅ |
| Error states | `ErrorBanner`: friendly first, details on demand, retry works, close has a tooltip | ✅ |
| Empty / offline states | `EmptyState.kind(offline)` icon + retry | ✅ |
| Interaction | `confirmAction` returns true only on explicit confirm | ✅ |
| Interaction | Disabled `ActionTile` shows its reason and ignores taps | ✅ |
| **Responsive + RTL + LTR + dark + large text** | Shared components at 320 px, 1.6× text, dark theme, **RTL and LTR**: no overflow | ✅ (2 tests) |
| Animation | `AnimatedNumber` settles on the exact value; the screen reader hears the final value; `null` → "—" | ✅ |
| **Reduced motion** | Numbers, bars, ring, pulse, scan pulse, skeleton show final state with **no scheduled frames** | ✅ |
| Loading states | `AnimatedProgressBar` semantics value; `null` + busy = indeterminate | ✅ |
| Data honesty | `ScoreRing` without a score shows "—" and "غير متاح" | ✅ |
| Animation performance | `ScanPulse` runs only while active **and** visible (`TickerMode`) | ✅ |
| Progressive disclosure | `MotionExpandable` hides details until tapped | ✅ |
| Charts | Touching the line chart selects a reading | ✅ |
| Performance | `LiveValue.history` keeps the same identity until a new reading | ✅ |
| Policy | `AppPolicies`: reduce motion on, text scale capped at 1.6×, haptics flag passed | ✅ |
| Safety | Vehicle not treated as moving without a fresh speed reading | ✅ |
| Settings persistence | Reduce motion + haptics saved and restored | ✅ |
| **Navigation** | Back from the Settings tab returns to Home | ✅ |
| **Responsive** | ≥ 840 px shows a `NavigationRail` (dark theme, no exceptions) | ✅ |
| Dashboard | Hero shows the connection action and "choose your vehicle" when disconnected | ✅ |
| Settings | Reduce motion toggles and persists; advanced tools collapsed by default | ✅ |
| Error states | Fault details: final state is a clear `EmptyState`; no "HTTP"/"Exception" text shown | ✅ |

The existing screen tests cover the redesigned screens at 360 px in Arabic/RTL. They still pass: scanner, live data, maintenance, notifications, trips, sync, AI analysis, reports, assistant, connection card, health, baseline, health record, widget/home. Several of them check "no overflow" while scrolling the whole screen.

## 25. Animation performance results

| Check | How | Result |
|---|---|---|
| Loops stop when the screen is hidden | `TickerMode` test on `ScanPulse`, plus `MotionSkeleton` (pre-existing test) | ✅ verified |
| Loops stop under reduced motion | Reduced-motion test (no scheduled frames) | ✅ verified |
| Live values never delayed | Code review + design: the number is not tweened; arc tween 320 ms vs ≥ 2 s poll | ✅ by design (not frame-measured) |
| Chart repaint only on new data | `LiveValue.history` identity test + `shouldRepaint` covering all inputs | ✅ verified (unit level) |
| 60 fps, CPU, memory, battery during live data / scans / AI streaming | Requires `flutter run --profile` + DevTools on a phone | ⏳ **not measured** |

## 26. Accessibility test results

| Item | Status |
|---|---|
| Contrast of semantic colours (both themes) | ✅ automated |
| Touch targets ≥ 48 (theme) / ≥ 44 (custom targets changed in this work) | ✅ by theme + code review; not audited for every widget |
| Tooltips on icon-only buttons | ✅ scripted scan of `lib/`: none missing after the fixes |
| Large text (1.6×) without overflow | ✅ shared components (automated); full screens at 1.6× not automated |
| Screen-reader labels (gauge, ring, bars, steps, tiles, checkbox) | ✅ added; semantics asserted for number, bar and ring. **TalkBack/VoiceOver walk-through: ⏳ needs a phone** |
| Reduced motion (OS + in-app + driving) | ✅ policy + components tested; **OS toggle on a real phone: ⏳** |

## 27. Regression results and adjusted existing tests

The full regression suite passes (555/555). The Bluetooth, OBD protocol, protocol detection, DTC, freeze frame, live data, health, baseline, maintenance, trips, notifications, AI assistant, AI analysis, PDF report, backend contract and vehicle management tests ran unchanged and passed.

Existing tests changed, with assertions kept:

| Test | Change | Why |
|---|---|---|
| `diagnostic_scanner_screen_test` — systems colour (dark) | Expects `Palette.dark.success` (readable green) instead of `AppColors.success`; the "not green" checks cover both greens | Dark mode now uses the 4.5:1 green |
| `diagnostic_scanner_screen_test` — partial result | Test viewport 9000 → 12000 px | Content is ~5 % taller with the larger minimum text |
| `maintenance_center_screen_test` — dialogs | `ensureVisible` before "تسجيل صيانة", scroll back up before "تحديث يدوي" | New summary strip moves the card below 600 px |
| `ai_reports_sync_screens_test` — session sheet | Scrolls until the 2nd session tile is built | Taller tiles |
| `ai_reports_sync_screens_test` — sync delete | `ensureVisible` before tapping "حذف" | Taller cards |
| `baseline_controller_test` — screen | `scrollUntilVisible` before "الجمع المحلي على هذا الجهاز" | New deviation markers make the first card taller |

## 28. Remaining issues and unverified functionality

**Needs a phone (not verified):**
- Visual check of every redesigned screen in light/dark, Arabic, at small (≤ 360 dp) and large phones and a tablet.
- Frame rate, CPU, memory and battery during live data, scans, AI streaming and PDF generation (`flutter run --profile`).
- TalkBack/VoiceOver walk-through.
- OS "remove animations" toggle.
- Haptics feel.
- Bluetooth-off and permission recovery buttons.

**Needs the Freematics device and a vehicle (not verified):**
- Discovery/connection/protocol-step animations against real phase changes.
- Scan progress pacing.
- Automatic motion reduction while driving (speed ≥ 5 km/h from live data).
- Gauge arc behaviour at real poll rates.

**Known limitations:**
- **No English UI.** There is no localisation layer: about 3,000 Arabic strings are in widgets. Components are direction-aware and tested in LTR, but an English UI needs a separate ARB migration (`UI_UX_AUDIT.md` R2).
- The "مؤقت" (temporary) home page is still reachable from the dashboard. Removing it needs the user's approval (`UI_UX_AUDIT.md` N6).
- Swipe-to-delete a notification has no undo (the notification center has no restore API; adding one is a data-layer change).
- Gauge ranges stay the PID encoding range (spec §9: no arbitrary "healthy" ranges).
- No before/after screenshots: APK builds and device runs are left to the user.

---

# Part 5 — Add vehicle: VIN button and odometer (2026-12-06)

## 29. Executed tests

| Run | Result |
|---|---|
| `flutter analyze` | No issues |
| `flutter test` (full suite) | 579 passed, 0 failed |
| New `test/vehicle_registration_reads_test.dart` | 12 passed |
| New `home_screen_test.dart` "add-vehicle form: …" | passed |

The new tests use **simulated** device replies. They are not real vehicle data.

**What the new tests cover:**
- VIN read straight from the ECU (`OBD 0902`, multi-frame) when the device's stored copy is `N/A`.
- A stored VIN that is valid is used without a second request.
- Failure reasons:
  - no Bluetooth → `bluetoothConnection`;
  - `ERR:NO_OBD` → `obdConnection`;
  - VIN not provided → `unsupportedPid`;
  - v1 firmware → `firmwareCompatibility`.
- Odometer from PID 01A6 only: `41 A6 00 1C 3F 4A` → 185,121.0 km. `NO DATA` → `unsupportedPid`. PID 31 is never requested.
- An odometer reading saved for a newly registered vehicle is stored under `vehicle:<id>` and does not change the displayed vehicle.
- Every failure kind yields a non-empty message, and Arabic-Indic digits parse correctly.
- Widget test: the form shows the odometer field and its read button. Both read buttons explain the failure when the phone is not connected, and manual entry works.

**Existing test adjusted:** `widget_test.dart` "اختيار المركبة متاح دون اتصال BLE" now expects the specific message, and centres the button before tapping it.

## 30. Not verified

- On a real phone, device and car:
  - VIN via `OBD 0902` on a car that provides it;
  - the odometer via PID 01A6 on a car that supports it.
- **On the user's Golf Mk4:** neither read can succeed while the device cannot connect to the ECU (Part 2 §12). The buttons will show "not connected to the car's computer", and manual entry is the way for that car.

---

# Part 6 — Automatic monitoring, smart alerts, vehicle images (2026-12-06)

Scope: `AUTOMATIC_VEHICLE_MONITORING_AND_SMART_ALERTS.md`. Details: `VEHICLE_MONITORING_IMPLEMENTATION.md`. Backend contract: `VEHICLE_MONITORING_BACKEND_REQUIREMENTS.md`.

## 31. Executed tests

| Run | Result |
|---|---|
| Baseline before any change | `flutter analyze` clean; `flutter test` 579 passed |
| `flutter analyze` (after) | **No issues** |
| `flutter test` (full suite, after) | **658 passed, 0 failed** |
| Existing tests changed | **None.** All 579 pre-existing tests pass unmodified, including the 24 alert-rule and 22 notification-center tests whose code was extended. |

**New test files:**

| File | Tests | Category |
|---|---|---|
| `test/vehicle_monitor_test.dart` | 11 | Unit (fake timers via `fake_async`) |
| `test/smart_alerts_test.dart` | 31 | Unit |
| `test/alert_dispatcher_test.dart` | 7 | Unit (fake timers) |
| `test/vehicle_image_customization_test.dart` | 17 | Unit + backend contract (`MockClient`) |
| `test/app_controller_monitoring_test.dart` | 8 | Simulation (scripted v2/v1 device replies, mocked HTTP) |
| `test/monitoring_ui_test.dart` | 5 | Widget (Arabic, RTL; 375 px phone for settings) |

## 32. Results by requirement (spec §9)

Status marks:
- ✅ passed in software (simulation, mock or unit)
- 🔒 needs a phone, vehicle or backend
- ⏳ not tested

| Requirement | Status | Evidence |
|---|---|---|
| Automatic diagnostic scanning every 60 s | ✅ / 🔒 | First scan at 15 s, then every 60 s start-to-start. No overlap with a 90 s read. Deferred while a user operation runs. Discarded if the vehicle changes mid-read. Change-only recording (`vehicle_monitor_test`). Controller end-to-end: P0217 recorded once over 3 identical scans, then recorded again when cleared (`app_controller_monitoring_test`). |
| Critical fault sound notifications | ✅ / 🔒 | Critical alert sent to the OS notifier as sticky, critical sound, with system and action. It is local and immediate, before persistence and before the backend analysis. **Audible playback not verified** (fake notifier). |
| High engine temperature alerts | ✅ / 🔒 | Warn → high → critical escalation with one candidate per sample. Hysteresis recovery. Normal warm-up is not a "rapid rise"; a hot engine climbing fast is flagged. Sensor sampling raises the critical alert without the Live Data screen (simulated legacy firmware). |
| Low fuel alerts | ✅ | Configurable low/critical thresholds; abnormal drop confirmed by several readings; slow consumption ignored |
| Abnormal battery voltage alerts | ✅ | Critical resting voltage; engine-start dip plus alternator step are not a fluctuation; real oscillation is flagged; existing rpm gating and voltage-source tests unchanged |
| Duplicate notification prevention | ✅ | Active-condition suppression; escalation passes; recovery re-arms; acknowledgement clears the sticky state; reminders max 3 and stop on resolve; no timers left behind |
| Bluetooth disconnection and reconnection | ✅ / 🔒 | Disconnect → monitor stops, status "Bluetooth disconnected"; reconnect → resumes (simulated status stream) |
| Background monitoring | ✅ (logic) / 🔒 | Foreground service follows preferences; status stays "active" in the background only while the service runs, otherwise "unavailable". **Real Android service and Doze behaviour not tested.** |
| Multiple vehicle data isolation | ✅ | Snapshots, alerts and resolution stay per vehicle; vehicle names kept per id; per-vehicle thresholds |
| Custom vehicle image selection | ✅ / 🔒 | Crop screen: normalise, rotate, crop, preview, return (widget test with a generated JPEG). **Real picker not tested.** |
| Camera and gallery integration | 🔒 | `image_picker` calls are behind `VehicleImagePickFn` and not executed in tests |
| Image persistence and synchronisation | ✅ | Survives a repository restart; one file per vehicle after replace; multipart upload with SHA-256 and idempotency key; mismatched confirmation rejected; endpoint missing → "local only"; another device's image downloaded and hash-verified, tampered one rejected; token never sent to a foreign host; HTTP refused |
| Default image restoration | ✅ | Restore deletes the local file and queues `DELETE`; the card falls back to the default image |
| Application performance | ✅ (static) / 🔒 | No endless animations (status pulse finite; a test caught the original infinite pulse); notify only on state change; sampling on its own cadence. **Not profiled on a device.** |
| Regression of existing functionality | ✅ | All 579 earlier tests pass unchanged |

## 33. Defects found and fixed by the new tests

| Found by | Problem | Fix |
|---|---|---|
| Widget test (`pumpAndSettle` never settled) | The monitoring status dot pulsed forever. That causes continuous frames on screen, which costs battery and can distract the driver. | Pulses 3 times on activation, then stays steady |
| Widget test (finder missed) | The "clear filters" button scrolled out of view at the end of the chip row | Pinned outside the scrolling row |
| Widget test (tap missed) | On short or landscape screens the crop screen overflowed and pushed its buttons off screen | The 16:9 frame shrinks to fit. Not scrollable, because vertical scrolling would fight the image pan gesture. |
| Rule test | The rapid-rise rule at 6 °C/min was close to a normal radiator-fan cycle on a hot day | Default raised to 8 °C/min, and the whole window must already be ≥ 95 °C |
| Code review during testing | Concurrent background syncs could start the Android service twice and lose track of it, leaking the wake lock | Syncs are serialized; the host checks the real service state before starting or stopping |

## 34. Tests requiring a phone, vehicle or backend

The manual plan is in `VEHICLE_MONITORING_IMPLEMENTATION.md` §15:
- the real 60-second cadence on hardware;
- OS notification sound, vibration and lock-screen display on Android 13/14/15 and iOS 17/18;
- foreground-service survival under Doze and OEM battery savers;
- camera and gallery permission flows;
- the backend endpoints VM1–VM12 once deployed.

## 35. Native build status

**Not built in this session** (APK and iOS builds are left to the user). The new native settings follow each plugin's documentation but are **unverified until the first build**:
- Gradle `coreLibraryDesugaring`;
- the foreground service manifest entry with `connectedDevice`;
- the `tools:node="remove"` on `RECEIVE_BOOT_COMPLETED`;
- `res/raw/keep.xml`;
- the AppDelegate notification-center delegate.

## 36. Not verified

Everything marked 🔒 above, and:
- the accuracy of the local DTC classification table on real cars;
- iOS time-sensitive delivery without the Apple capability;
- the generated sounds' loudness on device speakers.


---

# Part 7 — Automatic live data collection and sensor anomaly detection (2026-12-07)

Scope: `AUTOMATIC_LIVE_DATA_AND_ANOMALY_DETECTION.md`. Details:
- `AUTOMATIC_LIVE_DATA_COLLECTION_IMPLEMENTATION.md`
- `SENSOR_ANOMALY_DETECTION.md`
- Backend contract: `LIVE_DATA_MONITORING_BACKEND_REQUIREMENTS.md`

## 37. Executed tests

| Run | Result |
|---|---|
| Baseline before any change (commit `7e958b1`) | `flutter analyze` clean; `flutter test` 658 passed |
| `flutter analyze` (after) | **No issues** |
| `flutter test` (full suite, after) | **691 passed, 0 failed** |

**New and extended test files:**

| File | New tests | Category |
|---|---|---|
| `test/sensor_anomaly_test.dart` (new) | 21 | Unit: rules, drift, AI clamps, tracker lifecycle, DTC ↔ sensor suppression, reference ranges |
| `test/automatic_live_data_test.dart` (new) | 9 | Simulation: `AppController` with a simulated v2 ECU (bitmap discovery, per-PID replies, silence, latency), mocked HTTP |
| `test/vehicle_monitor_test.dart` | 2 | Unit (fake timers): adaptive interval and immediate collection; no orphan timer on a direct tick |
| `test/live_data_screen_test.dart` | 1 | Widget (Arabic, RTL): status chip, critical anomaly, expected range, link to the alert, disclaimer, collected without any Start button |

## 38. Results by requirement (spec §16)

Status marks:
- ✅ passed in software (simulation, mock or unit)
- 🔒 needs a phone, vehicle or backend

| Requirement | Status | Evidence |
|---|---|---|
| Collection starts automatically after connection | ✅ / 🔒 | Values, history (≥ 5 points) and the calculated boost exist with no screen mounted. Collection commands use low BLE priority. |
| Bluetooth alone is not vehicle communication | ✅ | Empty discovery → `ecuCommunicating = false`, status "vehicle disconnected", retry message, no ECU values; discovery retried every 15 s |
| Data and history available when opening the screen | ✅ | The screen renders controller state only. The widget test drives ticks through the monitor. |
| Monitoring continues on other screens | ✅ | No screen dependency (above) |
| DTC scan and live data without conflicts | ✅ / 🔒 | Separate chained timers; user reads are never "busy" because of collection; shared priority queue |
| High / low readings detected | ✅ | Coolant, voltage, fuel (existing); lean / rich trims; thermostat |
| Persistent fluctuations | ✅ | Unstable fuel pressure (CV over a 60 s window); existing voltage and idle fluctuation |
| Baseline deviation / gradual change | ✅ | Drift flagged with ≥ 2 days and ≥ 100 samples; never with less |
| Normal fluctuations ignored | ✅ | Trims ignored cold or in transients; steady rpm does not trigger "frozen" |
| Invalid readings not misleading | ✅ | Implausible jump held back one sample; out-of-range values become data-quality alerts only |
| Unsupported sensors | ✅ | Never requested; declared-but-silent PIDs paused while others keep flowing; status "unavailable" |
| Critical without unnecessary delay | ✅ | Coolant critical notified within 3 ticks (one hold-back by the plausibility filter, then confirmation) |
| Existing notification service only; no duplicates | ✅ | One notification for the anomaly; a P0217 scan during an active coolant alert does not ring again; reverse suppression too |
| Escalation and recovery | ✅ | One record per episode: confirmed → persistent → escalated → recovered; notification resolved on recovery |
| Audible critical alerts | ✅ / 🔒 | Critical goes through the existing dispatcher (fake notifier). **Playback not verified.** |
| Correct vehicle and sensor; vehicle switching | ✅ | Readings and anomalies isolated per vehicle key |
| Resumes after reconnection; revalidation | ✅ | Unresolved conditions re-armed (`markActive`) and recovered by fresh readings |
| No duplicate timers | ✅ | One active timer per cycle after direct ticks and `collectNow`; none after `dispose` |
| Stale readings | ✅ | Status "stale"; not evaluated |
| User pause respected | ✅ | Pause persists; resume collects immediately |
| AI thresholds safe | ✅ | Cannot relax coolant / oil / voltage limits beyond small margins; fuel values ignored; precedence user > manufacturer > AI > generic |
| Memory controlled | ✅ (static) / 🔒 | 300 points per value, ≤ 100 episodes per vehicle. **Not profiled on a device.** |
| Bluetooth stability under continuous collection | 🔒 | Needs the real device and vehicle |
| Background collection | ✅ (logic) / 🔒 | Background cadence selected. **Android Doze / OEM savers and iOS not tested.** |
| Existing functionality | ✅ | All earlier tests pass; 3 files adjusted for the intended behaviour change (§39) |

## 39. Existing tests adjusted

These adjustments follow the spec requirement "no manual start". No assertion was relaxed to hide a failure.

| File | Change |
|---|---|
| `test/vehicle_monitor_test.dart` | The fake port lost `livePollingActive` (removed from the port). The cadence test was renamed, and its "skip while the screen polls" half removed: there is no second poller. |
| `test/app_controller_monitoring_test.dart` | The fake device now answers `OBD 0100` and Mode 01 requests, because collection requires ECU communication. The sensor test expects `liveEnabled == true` after connecting, instead of `false`. |
| `test/live_data_screen_test.dart` | The helper no longer taps "بدء القراءة الحية" (Start live reading). It asserts that neither that button nor "القراءة الحية متوقفة" (Live reading stopped) is shown. |

## 40. Defects found and fixed by the new tests

| Found by | Problem | Fix |
|---|---|---|
| Widget test (`!timersPending` after dispose) | `VehicleMonitor.sensorTick` and `dtcTick` set the timer field to null without cancelling a pending timer. A direct tick, or any future caller, orphaned a timer that `dispose()` could not cancel, which could start a parallel cycle chain. | Cancel before clearing. The regression test fails without the fix (verified) and passes with it. |

## 41. Tests requiring a phone, vehicle or backend

- Real cadence and BLE throughput: v2 CAN at 2 s with 10–20 PIDs per batch; K-Line at 4 s; legacy at 5 s.
- Collection and DTC scans together over 30+ minutes of driving: dropped replies and queue latency.
- Rule behaviour on real engines: trims after warm-up, thermostat on a cold day, the frozen MAF / MAP watch during real driving, and drift after several days of baseline.
- Background collection on Android 13/14/15 with the screen off; iOS suspension.
- Backend: LM1–LM3, VM8 `aiSuggested` and the VM2/VM3 field additions, once deployed.

## 42. Not verified

Everything marked 🔒 above, and:
- the accuracy of the generic rule thresholds on real vehicles (they are not manufacturer values);
- AI-suggested ranges (the endpoint does not exist yet);
- **native build:** not built in this session. No native or plugin changes were made in this part.

---

# Part 8 — Vehicle catalog expansion, VIN decoding and Add Vehicle flow (2026-12-07)

Scope: `VEHICLE_CATALOG_EXPANSION_REQUIREMENTS.md`. Details:
- `VEHICLE_CATALOG_IMPLEMENTATION.md`
- Backend contract: `VEHICLE_CATALOG_BACKEND_REQUIREMENTS.md`

## 43. Executed tests

| Run | Result |
|---|---|
| Baseline before this part (working tree after Part 7) | `flutter analyze` clean; `flutter test` 691 passed |
| `flutter analyze lib test tool` (after) | **No issues**. A whole-project analyze also reports 8 findings, all in the untracked `video_production/` folder from earlier work; not touched. |
| `flutter test` (full suite, after) | **764 passed, 0 failed** (691 + 73 new) |
| Catalog build `dart run tool/vehicle_catalog/build_catalog.dart` | **0 errors, 0 warnings**:<br>• 157 manufacturers, 1,938 models, 2,015 generations, 8,790 engine options, 628 generations with trims, 280 VIN WMI codes<br>• `catalog.json` 1.6 MB (about 200 KB gzip)<br>• parse 45–92 ms on the dev Mac (JIT) |

**New and extended test files:**

| File | Tests | Category |
|---|---|---|
| `test/vehicle_catalog_expansion_test.dart` (new) | 28 | Unit, plus checks on the **real bundled catalog**:<br>• search-key normalisation, tolerant parsing, alias/Arabic/make-prefixed resolution, generations by year, WMI lookup<br>• legacy-list merge and seed fallback, missing or corrupt asset, one shared load<br>• years, popular, logo slugs, frequent selections<br>• NHTSA model lookup (mocked HTTP, cache, expiry, parent brand, errors)<br>• specs JSON and old records<br>• bundled asset: registered in `pubspec`, required brands, legacy compatibility, unique ids and aliases, logo slugs in the pinned index, WMI targets, every powertrain family |
| `test/vin_decoder_test.dart` (new) | 18 | Unit plus mocked HTTP:<br>• check digit, North-American year rule, 30-year candidates, plant country<br>• offline decode (NA, EU, group WMI, unknown)<br>• NHTSA parsing, rejection, merge, cache (restart and 180-day expiry), network failure not cached, `allowOnline:false` |
| `test/vehicle_spec_registration_test.dart` (new) | 20 | Unit and controller simulation:<br>• `VehicleSpecDraft` workflow (auto-fill only when unique, resets, manual names matched to the catalog, manual engine, "not sure")<br>• VIN application (empty-only vs explicit overwrite, unreliable year, group WMI, sub-brand switch, VIN badge cleared on edit)<br>• `AppController` registration stores specs and queues the outbox item; the current server defers it, the future endpoint delivers it, a 422 goes to failed<br>• select / restore / update; pre-release vehicles keep working<br>• HTTP `PUT …/specs/` shape and 404; corrupt store |
| `test/vehicle_selection_ui_test.dart` (new) | 4 | Widget (Arabic, RTL, light and dark, 360 px):<br>• steps 1–7 with sections, Arabic/alias search, filtering, details<br>• manual manufacturer entry<br>• full registration with offline VIN decode, NHTSA auto-lookup for a NA VIN, explicit apply, and the save validation message<br>• an existing vehicle's specs tile → editor → save (identity unchanged, summary shown) |
| `test/vehicle_image_service_test.dart` (extended) | +3 | Unit: an unrelated title is rejected; illustrative vs exact match; whole-token matching for short model names |

## 44. Results by requirement

Status marks:
- ✅ passed in software (unit, mock or widget)
- 🔒 needs a phone, vehicle or backend
- ⚠️ partial / limitation

| Requirement | Status | Evidence |
|---|---|---|
| §2 Manufacturer coverage (all listed brands, Libya/MENA focus) | ✅ | The bundled-asset test resolves every manufacturer named in the requirements (including KGM/SsangYong, Range Rover, Haval, Tank, Exeed, Hongqi, DS, CUPRA, Lada, Tata, Mahindra, Proton). 157 manufacturers, 1,938 models, 2,015 generations, 8,790 engine options, 628 generations with trims, 280 VIN WMI codes; 62 brands flagged as common in Libya/MENA. |
| §3 Models, generations, years, trims, engines, codes, fuel, transmission, body, drive, logo, image, market | ✅ / ⚠️ | Schema and UI support all of them. Depth varies by brand: engines and trims are partial for niche brands; values were omitted rather than guessed (see IMPLEMENTATION §2.1). |
| §3 Petrol, diesel, hybrid, PHEV, EV | ✅ | Asset test: every family present. MHEV, EREV, LPG, CNG, FCEV and flex are also supported. |
| §3 Same model and year ≠ same engine | ✅ | An engine is auto-selected only when exactly one exists; "not sure" and manual entry are always available. |
| §4 Data source research, combination, caching, offline, documentation | ✅ | IMPLEMENTATION §2 (live checks of NHTSA, CarQuery, open-vehicle-db, the logo dataset). Caches are tested (NHTSA models 30 d, VIN 180 d, images 30 d). The catalog is offline. |
| §4 Not hard-coded in UI components | ✅ | The data is in the asset; the UI reads it through `VehicleCatalog` injected via `AppController`. |
| §5 VIN decoding: manufacturer, model, year, specs | ✅ / 🔒 | Offline and NHTSA paths are tested with mocked HTTP. **The live NHTSA service was called manually during research only, not in the tests.** |
| §5 Manual registration, correction, unknown makes and models | ✅ | Widget test (manual make); draft tests (custom model, engine); explicit "apply" overwrite and per-field edits |
| §5 Never blocked by the external API | ✅ | Network failure → offline result + note; unknown WMI → manual; save needs only make, model, year and VIN (the existing backend requirement) |
| §6 Workflow 1–9, searchable lists, logos, A–Z, frequent, filtering, animations, loading, offline, manual, errors | ✅ | Widget tests. Static loading and failure notes. The catalog-load failure fallback is tested. Frequent selections are tested. |
| §6 Arabic RTL / English LTR / light / dark | ✅ / ⚠️ | Tests run in Arabic RTL, light and dark. English strings exist for the form, editor and card (no English widget test). A screenshot check found a bidi problem (Arabic words inside Latin engine labels); it was fixed by making technical labels Latin-only. |
| §7 Logos and images, custom images preserved, fallback, no unrelated image presented as exact | ✅ | Image tests (unrelated rejected, illustrative badge). Custom-image tests (Part 6) still pass unchanged. Catalog logo slugs are validated against the pinned index. |
| §8 Integration with diagnostics | ✅ / 🔒 | No diagnostic code path depends on catalog data. All earlier diagnostic, monitoring, report, assistant and maintenance tests pass. The report gets a specs section; the assistant header shows specs. **Not run against a real car or Freematics device.** |
| §9 No deletion; no duplicates; compatibility; normalisation; backend preserved; firmware untouched | ✅ | Legacy lists kept and merged (tests). Old JSON without specs loads. `POST /vehicles/` payload unchanged (test). Alias collisions are a build error. No firmware change. |
| §10 Backend document | ✅ | `VEHICLE_CATALOG_BACKEND_REQUIREMENTS.md` |

## 45. Existing tests adjusted

| File | Change |
|---|---|
| `test/vehicle_image_service_test.dart` | The mocked Commons page gained a realistic `title` ("File:2020 Toyota Corolla LE front.jpg"), and the test now also asserts `exactMatch`. Reason: by design, results whose title does not name the make and model are rejected (requirement §7). The query string assertion is unchanged. |

No other existing test was changed. The existing registration widget tests (`widget_test`, `home_screen_test`) pass unmodified against the new form.

## 46. Defects found and fixed by the new tests

| Found by | Problem | Fix |
|---|---|---|
| `vin_decoder_test` (timeouts) | `whenComplete(() => _inFlight.remove(vin))` returned the removed future, which is the `whenComplete` future itself, so every online decode waited on itself forever. | Block body that returns nothing |
| `vehicle_catalog_expansion_test` | The NHTSA model lookup double-encoded multi-word makes (`Land%2520Rover`), so such makes would never match. | URL built from path segments |
| `vehicle_selection_ui_test` | Picker section headers overflowed at 360 px. | `Expanded` plus ellipsis |
| `vehicle_selection_ui_test` | The manual-entry dialogs disposed their text controllers while the dialog was still animating out. | The dialogs own their controllers (`StatefulWidget`) |
| Screenshot review (fonts loaded) | Arabic words inside engine labels ("4 سلندر") were reordered by bidi between Latin codes. | Technical engine labels are Latin-only ("4 cyl", "turbo", "hp") |

## 47. Tests requiring a phone, vehicle or backend

- The registration flow on a real phone: keyboard, scrolling inside the sheet, logo loading over a real network, Commons images.
- A live NHTSA lookup from the phone (only manual `curl` calls were made during research).
- `PUT /api/vehicles/:id/specs/` once deployed (C1/C2). Today's server returns 404, so the item stays in the outbox.
- Reading the VIN from a real Freematics device into the decoder (the reading path is unchanged and already tested in simulation).
- The vehicles added through the catalog going through the existing diagnostic flows on real cars.

## 48. Not verified

- **Real-world accuracy of the catalog content.** It was authored with AI assistance under "omit if unsure" rules and validated structurally only (codes, years, duplicates, logos, WMI targets). It has not been checked against manufacturer documentation.
- Catalog parse time and memory on low-end phones. The parse runs in an isolate above 256 KB; it has not been profiled on a device.
- English-locale rendering of the new screens (strings exist; no widget test).
- **Native build:** not built in this session. No native, plugin or dependency changes were made; only an asset folder was added to `pubspec.yaml`.


# Part 9 — Home screen hero card and connection transition (2026-12-10)

Scope: `HOME_SCREEN_HERO_CARD_REDESIGN.md`. Changes: `CHANGELOG.md`. Motion spec: `ANIMATION_GUIDELINES.md` → Home connection transition.

## 49. Executed tests

| Run | Result |
|---|---|
| `flutter analyze lib test tool/dev_preview` | **No issues**. A whole-project analyze still reports the 8 pre-existing findings in the untracked `video_production/` folder; not touched. |
| `dart format` (changed files) | Clean |
| `flutter test` (full suite, final code) | **772 passed, 0 failed** (764 + 8 new) |
| iOS Simulator build | `flutter run` is blocked: CocoaPods is not installed, and the iOS project still has CocoaPods integration. The app was therefore built with `xcodebuild` on `ios/Runner.xcodeproj`, using the Flutter-generated config, plus a **command-line-only** `IPHONEOS_DEPLOYMENT_TARGET=15.0`, because Xcode 27 rejects the project's 13.0. **BUILD SUCCEEDED.** No project or system file was changed. `ios/Flutter/Generated.xcconfig` was regenerated back to `lib/main.dart` afterwards. |
| Android emulator | Not run. No AVD exists on this machine, and Gradle builds are left to the owner's terminal. |

**New test file:** `test/home_hero_card_test.dart`, 8 widget tests. It uses a scripted `BleObdService` fake that emits the same status stream as the real service.

| Test | Covers |
|---|---|
| connect → connecting → failed + Retry → connected | Real "connecting" state; duplicate taps send no second request; localized failure message and Retry; no false "connected"; a WelcomeFlightLayer appears; the image size is identical at mid-transition and at the end while the card rises; the card is removed at ~350 ms; repeated `connected` events do not replay; a drop restores the card with vehicle data intact |
| interrupted transition | A drop mid-flight removes the layer and reverses safely; a reconnect collapses again |
| sheet covers home | Connecting while a modal covers Home draws no flight over it; the final state is applied |
| reduced motion | Fade only, no flight layer |
| already connected at mount | No welcome card and no animation |
| English LTR vs Arabic RTL | Placement mirrors (identity, action buttons, year/odometer order); the VIN stays LTR |
| VIN copy | Clipboard text; message; check icon that reverts |
| 320 pt phone | No overflow (this found a real 5 px overflow, fixed in §52) |

## 50. iOS Simulator verification (simulated connection)

Development preview `tool/dev_preview/home_hero_preview.dart` on the iPhone 17 Pro and iPad mini (A17 Pro) simulators, iOS 26.5, debug build. The **Bluetooth service and backend are simulated**; this is not a physical-device test.

| Checked | Result |
|---|---|
| Arabic light: disconnected, connecting, failed + Retry, connected | Pass |
| English light: disconnected, connected (mirrored layout) | Pass |
| Arabic and English dark mode | Pass |
| Connected but ECU silent → "الجهاز متصل" (warning tone) | Pass |
| Drop connection → welcome card returns, data kept | Pass. The existing "unexpected disconnect" alert also raised the bell count. |
| ~350 ms collapse toward the badge, vehicle card rising, image unchanged | Pass. Checked frame by frame at ×5 slow motion: about 1.9 s at ×5, so ~375 ms including capture granularity. |
| VIN copy | Pass. Simulator clipboard = `KMHEC41BBBA229520`. |
| Switch vehicle, Edit photo, Health History, Diagnostic History | Pass. Each opens its existing sheet or screen. |
| iPad mini layout | Pass. Image capped at 300 pt; no clipping. |
| Runtime log | No Flutter exceptions, overflows or assertions. Only `BLE scan failed (CBManagerStateUnsupported)` from existing scan code, which is expected on a simulator. |

Captures are in `docs/screenshots/home_hero_card/` (01–12 plus two transition videos and a frame sheet). Capturing stopped at the owner's request. Reduced motion was verified by widget test only, not on the simulator.

## 51. Existing tests adjusted

| File | Change |
|---|---|
| `test/home_screen_test.dart` | New copy ("مرحباً بك في DriveScope", "الاتصال بالجهاز"). Still checks that Device Management opens, now from both the button and "إدارة الأجهزة". The identity is now nickname + "Toyota Camry" instead of the uppercase make line; added the edit-photo tooltip. |
| `test/ui_design_system_test.dart` | New welcome copy. The "اختر مركبتك" line moved to the vehicle card's empty state ("حدّد مركبة مسجّلة"). |
| `test/widget_test.dart` | New welcome title |

No assertion was removed without an equivalent check.

## 52. Defects found and fixed during this part

| Found by | Problem | Fix |
|---|---|---|
| 320 pt test | The welcome actions row overflowed by 5 px | Below 300 pt the link moves under the button |
| Simulator | "4 cyl" rendered as "cyl 4" inside Arabic text | Latin spec parts are rendered LTR |
| Simulator | The welcome card's shadow was clipped into a hard rectangle | Clip only while animating, and only at the bottom edge |
| Simulator | Year and odometer labels were not aligned | Tile content is top-aligned |
| Slow-motion frames | `emphasized` made the 350 ms collapse look like a jump | New `AppMotion.move` (easeInOutCubic) |
| Slow-motion frames | The flight layer could draw over a sheet or a pushed screen | No flight when Home is not the current route |

## 53. Not verified / requires hardware

- A real Freematics dongle connecting from the welcome card (`reconnectLastDevice()` path), and real ECU-silent detection.
- Android rendering and frame timing (no emulator; no Gradle build from this session).
- Frame rate on a physical device (`flutter run --profile`); the simulator ran a debug build.
- An English UI beyond this card. The app has no language switch, and other sections remain Arabic.


# Part 10 — Home vehicle overview carousel (2026-12-10)

Scope: `HOME_SCREEN_VEHICLE_OVERVIEW_CAROUSEL.md`. Changes: `CHANGELOG.md`. Component names: `UI_COMPONENT_REGISTRY.md`.

## 54. Executed tests

| Run | Result |
|---|---|
| `flutter analyze lib test tool/dev_preview` | **No issues** |
| `dart format` (changed files) | Clean |
| `flutter test` (full suite) | **779 passed, 0 failed** (772 + 7 new) |
| iOS Simulator (iPhone 17 Pro, development preview, simulated BLE, built with `xcodebuild` as in §49) | Launched; scrolled and swiped the home screen several times. Flutter inspector (DTD) `get_runtime_errors`: **none**. System log: no exceptions, overflows or assertions. The widget tree contained `VehicleOverviewCarousel`, all three pages, `VehicleOverviewPageIndicator` and `ViewMoreMaintenanceButton`. The «تفاصيل الاتصال والفحص» expandable was absent. |
| Screenshots / video / annotated screenshot | **Not captured.** The owner chose "No captures" for this task. `UI_COMPONENT_REGISTRY.md` has a numbered text diagram instead. Which page the blind swipes landed on could not be confirmed on the device. |

**New test file:** `test/vehicle_overview_carousel_test.dart`, 7 widget tests. It uses a v1-firmware fake device for live RPM and the in-memory Maintenance Center store.

| Test | Covers |
|---|---|
| structure | Carousel below the vehicle card; page order; health card unchanged without «تفاصيل الاتصال والفحص»; indicator navigation; fling swipe lands on the expected page index |
| empty favorites | `FavoriteGaugesEmptyState`; `OpenLiveDataButton` opens Live Data |
| favorite gauges | Live RPM 1726 with «تحديث مباشر»; after disconnect it shows «آخر قراءة» plus "not collecting" and is never live; removing a favorite with the star returns the empty state |
| maintenance | Counts 1 / 1 / 1; the unknown item has its own note and is not counted as healthy; priority order overdue → upcoming; «متأخر 3,500 كم»; View More opens `MaintenanceCenterScreen` |
| vehicle switch | Maintenance items from the previous vehicle are not shown |
| English + dark + 320 pt | English labels and remaining text; no overflow on any page (this found the stat-row overflow fixed in §56) |
| reduced motion | Indicator tap jumps straight to the page |

## 55. Requirements status

| Requirement | Status |
|---|---|
| Three pages in order, swipe and snap, animated indicator, no auto-rotation | Verified (widget tests) |
| Favorites from the existing system; Live Data's gauge reused; real-time updates; add and remove; empty state; Live Data button | Verified (widget tests, simulated device) |
| No duplicate polling, timers or subscriptions | By design: reads `AppController` only. The 5 s UI clock refreshes labels and sends no requests. |
| Unavailable vs stale vs historical, never stale-as-live | Verified for live, last reading and unavailable. Stale («قديمة») reuses the existing Live Data rule. |
| Health page preserved | Reused `VehicleOverviewCard`; only the requested removal and a label-overflow fix |
| Maintenance categories, counts, priority, progress, sync, no fabricated or unknown-as-healthy items, View More | Verified |
| Remove "Connection Details" (and "Scan") | The expandable was removed. The «الفحص الشامل» Tools tile was kept by the owner's choice. |
| RTL/LTR, light/dark, screen sizes, no overflow | Verified in widget tests (Arabic light, English dark, 320 pt and 390 pt) |
| Component naming plus registry | `UI_COMPONENT_REGISTRY.md` |
| Screenshots, annotated screenshot, video | Not produced, at the owner's request |

## 56. Defects found and fixed

| Found by | Problem | Fix |
|---|---|---|
| 320 pt English dark test | `VehicleOverviewCard` stat rows overflowed by 12–36 px (labels could not shrink). It was hidden before because the card sat below the fold in the old narrow test. | Labels are `Flexible` with an ellipsis |
| Carousel tests | Seeding maintenance inside `runAsync` deadlocked against the controller's own load in the fake-async zone | The test awaits the in-memory store directly |

Two test-only timing issues were also handled. The carousel height animates one frame after a page settles, so the tests pump frame by frame. This is not an app defect.

## 57. Not verified / requires hardware

- How the carousel looks on a device (no captures by request), and its frame rate (`flutter run --profile` on a phone).
- Favorite gauges with a real Freematics device and ECU (firmware v2 PIDs); only the v1 fake was used.
- Android.
- English rendering of the sensor labels and maintenance item titles. They come from Arabic-only catalogs, as elsewhere in the app.


# Part 11 — Vehicle hero image, quick AI bar, History in header, AI tab (2026-12-10)

Scope: `HOME_SCREEN_AI_AND_NAVIGATION_ENHANCEMENTS.md`. Changes: `CHANGELOG.md`. Components: `UI_COMPONENT_REGISTRY.md`.

## 58. Executed tests

| Run | Result |
|---|---|
| `flutter analyze lib test tool/dev_preview` | **No issues** |
| `dart format` (changed files) | Clean |
| `flutter test` (full suite) | **786 passed, 0 failed** (779 + 7 new) |
| iOS Simulator (iPhone 17 Pro, development preview, simulated BLE, `xcodebuild` as in §49) | Interactions confirmed through the Flutter widget inspector (DTD); details in §60. `get_runtime_errors`: **none**. System log: no exceptions, overflows or assertions. |
| Screenshots / video / annotated screenshot | **Not produced** (owner's instruction). `UI_COMPONENT_REGISTRY.md` has the numbered text diagram. |

**New test file:** `test/quick_ai_navigation_test.dart`, 7 widget tests.

| Test | Covers |
|---|---|
| bar position | The bar sits directly above `NavigationBar` (gap < 16 pt); the home list ends above it; scrolling Home does not move it |
| bar → assistant | Opens the existing `AssistantConversationScreen` (no second assistant screen); the composer has focus after the transition; selected vehicle context |
| no vehicle | The bar opens the AI tab (select-a-vehicle state) instead |
| AI tab | «المساعد الذكي» replaces «السجل»; the assistant is not built before its first visit; selected index 3; system back returns to Home |
| header History | Opens `HistoryScreen`; back pops |
| hero image | Height = `VehicleHeroImageContainer.heightFor` (3:2), larger than the old 16:9; tablet cap of 380 and the minimum of 200; switch and edit buttons kept |
| English + dark + 320 pt | English placeholder, tab label and History tooltip; no overflow in the header or bar |

**Existing test updated:** `test/widget_test.dart` now expects the «المساعد الذكي» tab and the header History button instead of a «السجل» tab.

## 59. Requirements status

| Requirement | Status |
|---|---|
| Larger, responsive hero image; no distortion; overlays, buttons, custom and API images kept | Verified in widget tests. How the crop looks on real photos was not checked visually (no captures). |
| Fixed AI bar above navigation; no overlap; safe area; carousel unaffected | Verified (widget tests; mounted on device) |
| Opens the existing assistant with the vehicle context, focus, and history kept | Verified (widget tests and device) |
| Direct text entry on Home | Not implemented by design: the brief allows it but doesn't require it, and typing in the assistant's own composer avoids lost or duplicated messages and keyboard conflicts on Home |
| Keyboard behavior | No keyboard on Home. The conversation screen focuses after its transition (tested). |
| History moved to the header; History screen and data preserved | Verified (widget tests and device) |
| AI tab replaces History; same assistant; back behavior | Verified (widget tests and device) |
| RTL/LTR, light/dark, sizes, no overflow | Widget tests (Arabic 390 pt, English dark 320 pt) |
| Animations (bar press, route transition, tab icon pop, History press, image size) | Implemented with `AppMotion` tokens; Reduced Motion respected. Smoothness on device not measured. |

## 60. Simulator interaction log (no captures)

Each step was confirmed by the widgets present in the live tree. The inspector returns the tree one request late, so every step was read twice.

1. At launch: `QuickAIConversationBar`, `HeaderHistoryButton`, `HomeNotificationBell`, `VehicleHeroImage` / `VehicleHeroImageContainer` and `VehicleOverviewCarousel` mounted; `VehicleAssistantScreen` **not** built (lazy).
2. Tapped the bar → `AssistantConversationScreen` present.
3. AppBar back → it is gone.
4. Tapped the AI tab → `VehicleAssistantScreen` built.
5. Tapped Home, then the header History button → `HistoryScreen` present.

## 61. Not verified / requires hardware

- How the larger crop looks on real custom and API photos; frame rate on a phone; Android.
- The assistant conversation against the real backend (the preview mocks the backend).
- English bottom-navigation labels other than "AI Assistant": the app's other tab labels are Arabic-only, as before.


# Part 12 — Home tools, All Tools screen, Tools tab and accent color (2026-12-10)

Scope: `TOOLS_NAVIGATION_AND_ACCENT_COLOR_ENHANCEMENTS.md`. Color documentation: `DESIGN_SYSTEM.md` §1.1a.

## 62. Executed tests

| Run | Result |
|---|---|
| `flutter analyze lib test tool/dev_preview` | **No issues** |
| `dart format` (the 12 changed files) | Clean. A whole-tree check still flags older files outside this task, which were left untouched. |
| `flutter test` (full suite) | **795 passed, 0 failed** (786 + 9 new) |
| Color research | Color Hunt read as text in the built-in browser (palette codes taken from page links). No images captured. |
| iOS Simulator (iPhone 17 Pro, development preview, `xcodebuild` as in §49) | Widget inspector: `AllToolsScreen` contains `ToolsHub` with **12** distinct `tool-grid-item` keys. After scrolling Home, `HomeQuickToolsSection` shows **3** `QuickToolCard`s (scan, maintenance, trips) and `ViewAllToolsButton`. `get_runtime_errors`: **none**. System log: no exceptions or overflows. |
| Images / screenshots / video | **None** (brief §11). Colors and layout on device were not visually inspected. |

**New test file:** `test/tools_navigation_accent_test.dart`, 9 tests.

| Test | Covers |
|---|---|
| home tools | Exactly 3 `QuickToolCard`s in order (scan → maintenance → trips, right to left in RTL); no other tool in the section; the scan card opens `DiagnosticScannerScreen` |
| View More and Tools tab | Both select `kToolsTabIndex` and show the single `AllToolsScreen` with 12 grid items; Trips opens `TripsScreen` |
| tab order | Home, Faults, Tools, Health, AI Assistant, Settings; Tools directly after Faults; header History and the quick AI bar kept |
| 12 tools | 12 unique ids, each building a distinct existing screen type |
| 320 pt dark | `onlyShowSelected` labels; no overflow |
| English | "Tools", "View More", "Comprehensive Scan"; all labels shown at 390 pt |
| accent wiring | Filled/elevated (rest, pressed, disabled), nav indicator, switch, FAB use `AppAccentColor` in both themes; `colorScheme.primary` unchanged |
| semantic colors | error/warning/success light and dark values unchanged |
| contrast | All accent pairs meet AA (text 4.5:1, non-text 3:1); values in §63 |

**Existing tests updated:**
- `ui_design_system_test.dart`: Settings is now tab 5.
- `vehicle_overview_carousel_test.dart`: Home has two "View More" buttons, so the check targets the maintenance one.

## 63. Contrast verification (WCAG 2.x)

| Pair | Ratio | Requirement |
|---|---|---|
| navy `#27374D` on accent `#FE7743` | 4.56 | AA text ✓ |
| white on accent (not used) | 2.65 | fails, which is why white is not used |
| `#B8461A` on white / `#F5F7FA` | 5.34 / 4.98 | AA text ✓ |
| `#FE7743` on `#172432` / `#27374D` | 5.94 / 4.56 | AA text ✓ |
| selected icon on indicator (light / dark) | 4.68 / 3.28 | non-text 3:1 ✓ |
| control `#B8461A` on card + white glyph | 5.34 / 5.34 | non-text 3:1 / text ✓ |
| dark control `#FE7743` on card + navy glyph | 4.56 / 4.56 | ✓ |
| pressed `#F06A38` + navy | 3.92 | transient pressed state only |

## 64. Requirements status

| Requirement | Status |
|---|---|
| Home shows only Comprehensive Scan, Maintenance Center and Trips, in order | Verified (tests and device tree) |
| View More → All Tools (12), with a smooth transition and press feedback | Verified; the tab transition and `MotionPress` reuse existing motion |
| All 12 existing tools listed and functional | 12 ids and distinct screens verified; Scan and Trips opened in tests; other tools use the same unchanged routes |
| Tools tab next to Faults; same screen as View More; AI tab, History and quick bar kept | Verified |
| Six-tab spacing and accessibility | `onlyShowSelected` below 64 pt per tab; 48 pt targets |
| Vibrant accent from Color Hunt, centralized tokens, selective use, semantic colors kept | Verified (tokens and theme tests; documented) |
| RTL/LTR, light/dark, sizes | Widget tests: Arabic 390, English 390, dark 320 |
| Visual inspection inside the emulator | Not possible without captures; functional checks were done through the inspector instead |

## 65. Not verified / limitations

- How the orange looks next to real vehicle photos and dark surfaces on a device (no captures by instruction).
- Frame rate on a phone; Android.
- Other screens' explicit button colors (styles set per screen) were not changed by design. Theme defaults now give their filled and elevated buttons the accent.

---

# Part 13 — Smart Welcome Back and odometer synchronization (2026-12-11)

Scope: `SMART_WELCOME_AND_ODOMETER_SYNCHRONIZATION.md`. All trips, absences and ECU readings below are **simulated**.

## 66. Executed tests

| Command | Result |
|---|---|
| `flutter analyze --no-pub lib test tool/dev_preview` | No issues |
| `flutter test --no-pub` | **878 passed, 0 failed** (795 existing + 83 new; none of the existing ones changed) |

| New file | Tests | Covers |
|---|---|---|
| `test/odometer_synchronization_test.dart` | 41 | Adding, duplicates, crashes, corrections, ECU, several devices, history, maintenance |
| `test/odometer_sync_integration_test.dart` | 18 | Real `AppController`: trip → odometer → outbox → mock server; automatic recording default and saved choice; dialogs and history UI |
| `test/smart_welcome_back_test.dart` | 24 | Activity tracking, messages, card, layouts |

**Do the tests catch mistakes?** Four deliberate errors were introduced and reverted. Three were caught at once; the fourth (a deleted trip returning) showed a weak test, which was strengthened and now catches it. One error also made the app loop, so a guard was added in `setTripEstimate`.

## 67. Required scenarios

| Scenario | Result |
|---|---|
| Return before / after 48 h; no repeat; dismissal | Passed (tests + simulator) |
| Manual odometer update; vehicle details action | Passed |
| One trip, several trips, duplicate completion | Passed (tests + simulator) |
| Repeated API requests (503 then retry) | Passed: one idempotency key, value unchanged |
| Restart during processing; interrupted trip | Passed |
| Offline trip, then reconnect | Passed |
| Late and out-of-order trips | Passed |
| Manual reference corrections | Passed |
| Direct ECU readings | Passed with simulated readings |
| No initial reading | Passed |
| Editing / deleting a processed trip | Passed (service level; the app has no trip editor) |
| Several devices | Passed against a mock server only |
| Switching vehicles | Passed |
| Maintenance recalculation; no duplicate alert | Passed |
| RTL / LTR, light / dark, 320–1024 pt, text ×1.6 | Passed, no overflow |
| Kilometers / miles | **Not applicable:** the app has no miles setting |
| Regression | All 795 existing tests pass |

## 68. Simulator run (iPhone 17 Pro, no captures)

Development preview with `PREVIEW_SCENARIO=odometer`, read from the device log:

| Step | Observed |
|---|---|
| Away 47 h / 49 h | Card absent / shown (370×206 pt) |
| Arabic and English, light and dark | Card and texts correct; "Later" mirrors; 48 pt high |
| Later | Card gone |
| Update odometer | Maintenance Center with the dialog open |
| 3 km simulated trip | 129,204 → 129,207 km, estimated |
| Same trip completed 3 more times | Still 129,207 km |
| Relaunch | 129,207 km; card not repeated |
| Exceptions or overflows | 0 |

## 69. Defects found and fixed during the work

- At launch the welcome message could be written before the vehicle was restored. It now waits for the data.
- Live ECU readings queued one upload per sample and could push trips out of the 300-item queue. Now every 1 km or 10 min.
- An automatic reading arriving while the history was loading could overwrite it. It is now skipped.

## 70. Not verified

- A real Freematics device, vehicle or drive; Android; a physical phone.
- The production server: no request was sent to it.
- How the card looks: no captures by instruction, so position, size and text were checked from the log instead.

---

# Part 14 — Trip routes, telemetry, automatic finish, page information (2026-12-11)

Scope: `TRIP_ROUTE_AND_TELEMETRY_ENHANCEMENTS.md`. All device replies, positions, fuel and trips are **simulated**.

## 71. Executed tests

| Command | Result |
|---|---|
| `flutter analyze --no-pub lib test tool/dev_preview` | No issues |
| `flutter test --no-pub` | **981 passed, 0 failed** (878 existing + 103 new) |

| New file | Tests | Covers |
|---|---|---|
| `test/trip_route_telemetry_test.dart` | 49 | Filter, storage, GNSS, consent, odometer, fuel, finish rules, full trips through `AppController` |
| `test/street_map_test.dart` | 22 | Tile positions, consent, cache, limits, offline, layout |
| `test/trip_route_ui_test.dart` | 32 | Map, markers, details, consent, information button on 10 pages |

Three existing tests were updated for required behaviour: two notes that moved into the information button, and the end odometer, which is now calculated.

Six deliberate errors (ignoring consent, battery keeping a trip open, accepting jumps, diesel estimate, logging coordinates, ending on a blip) were each caught, then reverted.

## 72. Required scenarios

| Area | Result |
|---|---|
| Route: record, save in steps, show, markers, no signal, lost signal, invalid, duplicate, long (6,000 points) | Passed |
| Odometer: start, end, manual, missing, ECU, applied once | Passed |
| Fuel: levels, consumption, unsupported, missing, refuelling, estimate | Passed |
| Finish: normal, disconnect, short dropout, confirmed loss, ECU silence, repeated events, app closed, offline | Passed |
| Interface: details, map, information buttons, RTL/LTR, light/dark, 320–1024 pt, text ×1.6 | Passed |
| Phone location | **Not applicable:** not added |
| Upload after reconnect | Covered by Part 13; unchanged |

## 73. Simulator run (iPhone 17 Pro, no captures)

Development preview with `PREVIEW_SCENARIO=trip`, read from the device log:

| Step | Observed |
|---|---|
| 45 s trip | 0.74 km, 9 route points, 0 gaps, odometer 129,210.61 → 129,211.35, fuel 65 → 60% |
| Map in Arabic light, Arabic dark, English dark | 402×643 pt; information button left in Arabic, right in English; 48 pt |
| Trip details | Odometer and fuel cards shown, route button active |
| 20 s dropout, then readings return | Same trip continues, one gap |
| No readings for 130 s | Saved as partial, `connectionLost` |
| Relaunch | Trips and route (10 points) still there |
| Exceptions or overflows | 0 |
| Coordinates in the log | None |

**Street map** (`PREVIEW_SCENARIO=map`, real OpenStreetMap service, one ordinary view): nothing requested before consent; then 12 tiles drawn in light and dark, credit visible, no failures.

## 74. Defects found and fixed during the work

- The map credit overlapped the buttons on a 320 pt screen.
- Closing the map without using "fit" caused an error.
- The start marker could sit under the fit button, and round-trip labels could overlap or leave the screen.
- Existing: battery-only readings kept a trip open with the key off.

## 75. Not verified

- Real location reception from the Freematics device, a real drive, Android, a physical phone.
- The production server: no request was sent to it.
- How the screens look: no captures by instruction, so positions, sizes and text were checked from the log.

---

# Part 15 — Concise fault cards and AI answers (2026-12-11)

Scope: `AI_DIAGNOSTICS_AND_ASSISTANT_ENHANCEMENTS.md`. All faults, readings and AI answers are **simulated**.

## 76. Executed tests

| Command | Result |
|---|---|
| `flutter analyze --no-pub lib test tool/dev_preview` | No issues |
| `flutter test --no-pub` | **1,042 passed, 0 failed** (981 existing + 61 new) |

| New file | Covers |
|---|---|
| `test/dtc_fault_insight_test.dart` | Grouping, association, severity, components, repair rules, related faults, saved results, request, fallback |
| `test/ai_response_condenser_test.dart` | Short answer, safety, multiple codes, request for detail |
| `test/diagnostic_fault_card_test.dart` | Cards, details, layout, offline, duplicate requests, critical alerts |

One existing test was updated: assistant evidence is now behind «التفاصيل والأدلة», so the test opens it first. All its checks remain.

Twelve deliberate errors (lowering a critical fault, merging ECUs, repeating requests, hiding a safety warning, unconditional replacement, and others) were each caught, then reverted.

## 77. Required scenarios

| Area | Result |
|---|---|
| Single and multiple codes; stored, pending, permanent, confirmed, intermittent | Passed |
| Manufacturer-specific and unknown codes | Passed |
| Same code in two ECUs; correct association | Passed |
| Severity, inspection, cleaning, repair, conditional replacement | Passed |
| Related faults, and no invented relation | Passed |
| Missing context, server errors, offline | Passed |
| Duplicate requests and late answers | Passed |
| Old saved results | Passed |
| Critical alert while the AI service is down | Passed |
| Short assistant answers, several codes, "more detail" | Passed |
| Maintenance answers | Layout only; the answer text comes from the server |
| RTL/LTR, light/dark, 320 pt, text ×1.6 | Passed |

## 78. Simulator run (iPhone 17 Pro, no captures)

`PREVIEW_SCENARIO=faults`, read from the device log:

| Step | Observed |
|---|---|
| Scan: P0171 (two ECUs), P0174, P0217, P1234 | All read; critical alert for P0217 |
| AI service down | Cards shown with initial guidance |
| AI service back | Cards updated; P0217 stays critical although the server said "low" |
| Same faults again | 0 new requests |
| Arabic and English, light and dark | Cards 370 pt wide, 356–374 pt tall |
| Details of P0171 from ECU 7E9 | Correct ECU shown |
| Long assistant answer | Folded; evidence hidden until opened |
| Exceptions or overflows | 0 |

## 79. Defects found and fixed during the work

- A refresh during a slow analysis could wait for an answer that was then discarded. Found in review, before testing.
- Existing: a slow, older analysis could replace a newer one.

## 80. Not verified

- The production server: no analysis request was sent to it.
- Real Gemini answers with the new prompts.
- A real car, the Freematics device, Android, a physical phone.
- How the cards look: no captures by instruction.

# Part 16 — Server reply for AI diagnostics and the assistant (2026-12-12)

Scope: `AI_DIAGNOSTICS_FRONTEND_CHANGES.md`. All server replies are **simulated** (`MockClient`); the backend is not deployed.

| §10 case | Test | Result |
|---|---|---|
| 1. v2 request, every `observationId` back to its ECU | `ai_diagnostics_frontend_changes_test.dart` | Passed |
| 2. 503 → "temporarily unavailable", codes stay (also 504, empty 503, 429-style texts, legacy `200 analysis_failed`) | same file, `dtc_fault_insight_test.dart` | Passed |
| 3. `severityPercentage`/`confidence`/`nextAction` null, no `safetyNote`, component without reason — model, mapper, card | same file | Passed |
| 4. `P4000` → invalid-code row, no request; mixed with a valid code | same file | Passed |
| 400: codes only once, validator text hidden; 413: lighter, then codes only | same file | Passed |
| 5. "اشرح بالتفصيل" sends `detailed`; regenerate sends no mode | `vehicle_assistant_controller_test.dart` | Passed |
| 6. Retry after a network error sends the identical body (simulated 409 on any difference) | same file | Passed |
| 7. Assistant fault card with and without `likelyCause`; length limits | `ai_diagnostics_frontend_changes_test.dart` | Passed |

Full suite: 1084 passed. `flutter analyze`: only the 9 existing issues under `video_production/`.

Not verified: the real server, real Gemini answers, a device or phone, how the cards look (no captures by instruction).

# Part 17 — Accent colour changed to #22D3EE (2026-12-13)

`AppAccentColor` now uses cyan `#22D3EE` instead of orange `#FE7743`. Only `lib/theme/app_colors.dart` and the base-colour assertion in `test/tools_navigation_accent_test.dart` changed. Components read the tokens, so no screen code changed.

| Pair | Ratio | Requirement |
|---|---|---|
| navy `#27374D` on accent `#22D3EE` | 6.68 | AA text ✓ |
| white on accent (not used) | 1.81 | fails |
| `#0E7490` on white / `#F5F7FA` | 5.36 / 4.99 | AA text ✓ |
| `#22D3EE` on `#172432` / `#27374D` | 8.71 / 6.68 | AA text ✓ |
| selected icon on indicator (light `#CFFAFE` / dark `#164E63`) | 4.79 / 5.04 | non-text 3:1 ✓ |
| control `#0E7490` on card + white glyph | 5.36 / 5.36 | ✓ |
| dark control `#22D3EE` on card + navy glyph | 6.68 / 6.68 | ✓ |
| pressed `#06B6D4` + navy | 4.97 | ✓ |

Full suite: 1084 passed. `flutter analyze lib test`: no issues. Not checked on a device.

# Part 18 — Yellow accent #FFDE42 and black-and-white interface (2026-12-13)

`AppAccentColor` now uses `#FFDE42`, and the neutral palette (`primary`, backgrounds, cards, text, borders, shadows) moved from slate blue to black, white and greys. The semantic status colours are unchanged. Only `lib/theme/app_colors.dart`, `lib/theme/app_tokens.dart`, comments in `home_screen.dart` and two colour assertions in tests changed. Contrast values are in `DESIGN_SYSTEM.md`.

- `flutter analyze lib test`: no issues.
- `flutter test -j 4`: **1085 passed**.
- With the default concurrency, one `street_map_test.dart` test failed once, a different one each time. Both pass alone (22/22). That file waits a fixed 80 ms in real time, so it is load-sensitive and unrelated to colours.
- Not checked visually on a device.

# Part 19 — Owner palette with the #FFD369 accent (2026-12-13)

The owner's table was applied to the background, cards, secondary elements, main colour (as `AppAccentColor.base`), main and secondary text, and borders, in both modes. Only `lib/theme/app_colors.dart`, comments in `home_screen.dart` and two colour assertions in tests changed. Contrast values are in `DESIGN_SYSTEM.md`.

- `flutter analyze lib test`: no issues.
- `flutter test -j 4`: **1085 passed**.
- Watch: semantic text on `#EEEEEE` is 4.24–4.89:1.
- Not checked visually on a device.

Tool buttons now use `#FFD369` (a new test in `tools_navigation_accent_test.dart` covers the Home quick tools, «عرض المزيد» and all 12 tools in the grid). `flutter test -j 4`: **1086 passed**.

Welcome card: fill `#EEEEEE` / `#222831`, `#FFD369` border and button. `home_hero_card_test.dart` checks both modes. `flutter test -j 4`: **1087 passed**.

# Part 20 — Bluetooth auto-reconnect (2026-12-15)

`test/ble_auto_reconnect_test.dart` (10 tests) runs the real `BleObdService` and `flutter_blue_plus` over a fake platform. Against the previous logic 7 of the 10 failed.

| Case | Before | Now |
|---|---|---|
| Sudden drop | Reconnected | Reconnects |
| Bluetooth off then on (Android sequence `turningOff → off → turningOn → on`) | Never reconnected | Reconnects |
| Bluetooth off during a reconnect attempt | Failed | Reconnects |
| Device away longer than the quick attempts | Gave up | Keeps trying |
| Drop during setup of a user connection | Error, no retry | Reconnects |
| Device silent to the first `VER?` after a restart | Treated as v1 | Asked again |
| Manual attempt fails while the device is away | No retry | Keeps trying |
| Return to the app | Waited for the timer | Immediate attempt |
| User disconnect, idle or during a reconnect | Stayed disconnected | Stays disconnected |

- `flutter analyze lib test`: no issues.
- `flutter test`: **1097 passed**.
- **Not tested with a real Freematics device, car or phone.**
- Firmware observation (read from the source, not changed): after 180 s below 2 km/h the device enters standby, and `RESET_AFTER_WAKEUP 1` restarts it on the next movement, which drops Bluetooth.

# Part 21 — Ended trips count as complete (2026-12-16)

- 12 existing tests asserted the old rule (a dropout makes a trip partial) and were updated to the owner's new rule. One new test covers trips saved earlier as partial. `trips_screen_test.dart` also checks that the explanation above the readings is gone.
- `flutter analyze lib test`: no issues.
- `flutter test`: **1098 passed**.
- Not tested with a real device, car or the production server.

# Part 22 — Trips and routes always recorded (2026-12-16)

- New or changed tests: a saved «off» from an older version is ignored; a new connection resumes recording after a manual stop; the Trips page has no switches; route positions are read during a trip without asking; «حذف كل المسارات» still asks for confirmation.
- `flutter analyze lib test`: no issues.
- `flutter test`: **1099 passed**.
- Not tested with a real device, car or GPS signal.

# Part 23 — Deleting a trip keeps the odometer (2026-12-16)

- Nine existing tests asserted the subtraction and were updated: deletion in the app, from another phone, by the server (`409 TRIP_DELETED`), before upload, after the server subtracts it, and overlapping trips.
- `flutter analyze lib test`: no issues.
- `flutter test`: **1099 passed**.
- Not tested against the production server.

# Part 24 — Send button in the assistant chat (2026-12-16)

- `vehicle_assistant_screen_test.dart` (2 new tests): icon contrast above 4.5:1 in light mode; «جارٍ الإرسال…» until the server accepts the message, then the answer phases, then stop; no overflow at 320 px with 2× text in Arabic and English.
- `flutter analyze lib test`: no issues.
- `flutter test`: **1101 passed**.
- Not tested with the production server. No captures, by instruction.

# Part 25 — Assistant answers: «إظهار المزيد» (2026-12-16)

- New test: one button hides and shows everything after the answer, the choice survives scrolling, and critical answers start open. The conversation tests (Arabic and English) now open «إظهار المزيد» first.
- `flutter analyze lib test`: no issues.
- `flutter test`: **1102 passed**.
- Not tested with the production server. No captures, by instruction.

# Part 26 — Maintenance cards in assistant answers (2026-12-16)

- 6 new tests with the data from the owner's phone screenshot: overdue by distance, due now, overdue by date, custom items, English, and the card itself. They also pass in a time zone west of UTC (the day does not shift).
- `flutter analyze lib test`: no issues.
- `flutter test -j 2`: **1108 passed**.
- Not tested with the production server.

# Part 27 — Appearance and colours, and «اسأل AI» everywhere (2026-12-16)

- `test/theme_customization_test.dart` (33 new tests):
  - Contrast of every palette, and of 128 arbitrary user colours, in light and dark mode: text 4.5:1, controls 3:1.
  - Interface colours stay distinguishable from the critical red; status colours are the same in every palette.
  - Saving, restoring after a restart, reset, and damaged or wrong-type saved values.
  - The page: every palette, preview before applying, cancel, back with unsaved changes, colour code, dragging the picker, light mode, Arabic RTL and English LTR, no overflow at 320, 390 and 1024 px with text up to 1.4×.
  - The full app changes colour without a restart.
- Default theme compared with the previous version: 2,482 lines of theme properties, identical.
- `flutter analyze lib test`: no issues.
- `flutter test -j 2`: **1141 passed**.
- iOS simulator (iPhone 17 Pro): in the running app, the page opened, all nine choices were selected, Electric Blue was applied and survived a restart, then the original was restored. No errors in the log. Checked through the app's state, without captures, by instruction.
- Clipping measured with a real Arabic font: none in Arabic. In English at 320 px with 1.4× text, the page title and "System" are cut.
- Not tested on Android or a real phone, and the colours have not been reviewed by eye.

# Part 28 — 3D car view (2026-12-16)

- `test/vehicle_3d_test.dart` (34 new tests): every body type gives a sound, symmetric model with realistic size, standing on the ground; the body type follows the user's specifications, then the catalogue; swiping in Arabic and English, also from over the car's name; the last page and the colour survive a restart; damaged saved values; rotating, zooming, resetting, reduced motion; no overflow at 320 px with 1.6× text, in landscape and on a tablet; nothing is redrawn while the car is still.
- Three existing test files now look for `VehicleHeroImage` instead of `VehicleImageCard`, because the photo is the second page.
- Found and fixed while testing: wheel wells reached below the ground, a wrong accessibility annotation, and an error when closing the 3D page without touching it.
- `flutter analyze lib test`: no issues.
- `flutter test -j 2`: **1175 passed**.
- iOS simulator: the app restarted, switched 3D → photo → 3D, opened the 3D page, spun the car and closed it. No errors in the log.
- The bare models were reviewed in temporary images outside the project. No app captures were made.
- Not tested on Android or a real phone; drawing speed on weak phones is not measured.

# Part 29 — 3D Virtual Garage (2026-12-16)

- `test/garage_logic_test.dart` (27 new tests): bundled models match their checksums and contain the required parts; the engine page allows no network; matching in every category; 5,000 models; damaged or dangerous files refused; download progress, offline use, one download for two requests, cancelling, size limit; saved settings; health map never calls an unscanned system healthy.
- `test/virtual_garage_screen_test.dart` (33 new tests): approval and refusal, colour without reloading, undo, compare, restore, save, unsupported controls hidden, vehicle switching, moving car, phones without WebGL, failures and retry, health details, full screen, repeated opening, and no overflow in Arabic and English, light and dark, at 320 px, landscape and tablet.
- `flutter analyze lib test tool/virtual_garage`: no issues.
- `flutter test -j 2`: **1235 passed**.
- iOS simulator and performance: `3D_VIRTUAL_GARAGE_IMPLEMENTATION_REPORT.md` §7 and §8.
- Not tested on Android, a real phone, with a connected car, or with a screen reader.

# Part 30 — Earlier 3D page removed (2026-12-16)

- `Vehicle3DScreen` and its text were deleted with the owner's approval. The Virtual Garage replaced it and nothing opened it.
- Its rotation, zoom and reduced-motion tests now run on `Vehicle3DStage`, which the garage uses. The custom colour test moved to the garage screen.
- `flutter analyze lib test`: no issues.
- `flutter test -j 2`: **1235 passed**.

# Part 31 — Live motion in the garage (2026-12-16)

- `test/vehicle_motion_tracker_test.dart` (12 new), 14 new in `virtual_garage_screen_test.dart`, 1 in `garage_logic_test.dart`, and 7 engine tests (`npm test` in `tool/virtual_garage/engine`).
- `flutter analyze lib test tool/virtual_garage`: no issues.
- `flutter test -j 2`: **1262 passed**.
- iOS simulator with the demo drive: 59 frames a second in every scene, no errors.
- Not tested with a real car, device or phone. What needs them: `REALTIME_3D_VEHICLE_MOTION_IMPLEMENTATION_REPORT.md` §8.

# Part 32 — Driving mode tab, modern cars, trips (2026-12-17)

- `flutter analyze lib test tool/virtual_garage`: no issues. `flutter test -j 2`: **1275 passed**. Engine tests: 7 passed.
- New tests: the five tabs, Faults and Health from Tools, driving mode built on first visit only, back button, engine released and reloaded, trip ending on three kinds of disconnect, late readings after a disconnect, every place's files, credits of every licensed model.
- iOS simulator: 59 frames a second in all garage places and all five roads, no errors in the log.
- Not tested: a phone, Android, a real car, or a real disconnect.

# Part 33 — Simpler session analysis (2026-12-17)

- New in `test/ai_reports_sync_screens_test.dart`: filters behind one icon at two screen sizes, five sessions a page, selection kept across pages, page reset by a filter. Folded session details, timeline and result cards, safety cue on a closed card, disclaimer at the top.
- `test/virtual_garage_screen_test.dart`: one test now waits for its message instead of a fixed time; it failed once under load.

# Part 34 — Switch above the Home cards (2026-12-17)

- New in `test/vehicle_overview_carousel_test.dart`: the switch is above the cards, names them, follows a drag and opens a page on tap, in Arabic and English, down to 320 points.

# Part 35 — Tools order and faults screen (2026-12-17)

- New in `test/tools_navigation_accent_test.dart`: the tools start from the left in the requested order, in both languages. `test/widget_test.dart` and `test/diagnostic_fault_card_test.dart` check that the faults screen has no other cards.

# Part 36 — Real doors and lights in Driving Mode (2026-12-17)

- **Firmware 5.3.0, host simulation:** library 38 tests / 219 checks, engine 34 tests / 454 checks, 0 failures. 14 new `monitor_*` tests: line forms, ambiguous lines rejected, nothing but `ATH1/ATM1/ATM0/ATH0` sent, idle without a client, refused on K-Line, refused while moving, paged scan, longest reply fits, silent bus, unreadable lines, co-processor stuck in listening mode, OBD errors have priority, BLE answered during a scan.
- **Firmware build:** PlatformIO, `espressif32@5.2.0`: success, RAM 54,120 B (16.5 %), Flash 1,528,629 B (48.6 %).
- **App:** new `test/body_signals_test.dart`, `test/body_signals_screen_test.dart`, 3 tests in `test/virtual_garage_screen_test.dart`, 2 in `test/automatic_live_data_test.dart` (device to Driving Mode through the real controller; older firmware never receives a `MON` command).
- `flutter analyze lib test`: no issues. `flutter test -j 2`: **1324 passed**.
- iOS simulator: the app restarts without errors in the log. The demo drive (development build) now includes a door, the trunk and lights.
- **Device (2026-12-17):** 5.3.0 flashed to the ONE+ after a full, verified backup. It boots, keeps its settings, finds GNSS and runs the detection rounds: 75 s over serial, one boot, no crash. With no car attached it reports no ECU, as before. Its stored protocol is CAN 11-bit 500k, so the last car it connected to uses CAN.
- **Not tested: the `MON` commands over Bluetooth, and any real car.** The text form of received frames is an assumption until then.

**Vehicle test (after flashing 5.3.0, car parked, ignition on, CAN car):**

| # | Step | Pass |
|---|---|---|
| B1 | Connect. Live data, DTC and VIN as before | Same as 5.2.1 |
| B2 | Open «أبواب سيارتي وأضواؤها» | No reason shown, or a clear one (`NOT_CAN`, `SILENT`, `FORMAT`) |
| B3 | Set up the driver door, then every other door | «تم التعريف» |
| B4 | Open and close each door, watch the list and Driving Mode | Right door within about 4 s |
| B5 | Repeat with headlights and both turn signals | Same |
| B6 | Keep Driving Mode open for 10 minutes with the engine running | Live data does not stop; `MON?` shows `ERR=NONE` |
| B7 | If `FORMAT`: copy the messages | Send them, to adapt the parser |

# Part 37 — Accounts and fleet management (2026-12-17)

- New: `test/auth_test.dart` (31), `test/fleet_test.dart` (28), `test/account_fleet_screens_test.dart` (36), on an isolated fake server (`test/support/fake_account_server.dart`). No production data and no real server.
- Covered: registration, code limits and expiry, sign-in, recovery, token renewal and reuse, offline limits, account switching, tokens never leaving for another address, data separation, roles and ceilings, lost access, view-only cars, telemetry rate and consent, paging, search races, every screen in both languages, themes and three sizes.
- `flutter analyze lib test`: no issues. `flutter test -j 2`: **1419 passed**, twice.
- One earlier run failed in `test/vin_registration_test.dart`: the fleet telemetry service did not tolerate broken phone storage. Fixed there and in the fleet controller, with a test.
- iOS simulator: build succeeded. 16 new screens in 3 combinations with isolated data: 0 errors. Keychain write, read and clear work. The real app starts with its existing data and 0 errors.
- **Not tested:** the real server (it has no accounts or fleets), email delivery, Android, a real phone, a screen reader, the OBD device, a real car.

# Part 38 — Matched to the new server (2026-12-17)

- New: `test/server_reply_test.dart` (10), 7 tests in `test/account_fleet_screens_test.dart`. They cover the server team's suggested app tests: expired token (one refresh, one repeat), a car saved before the account (same id, waiting trips uploaded), sign-out without an old token, first password, fleet assistant ids, sleeping server.
- `flutter analyze lib test`: no issues. `flutter test -j 2`: **1436 passed**.
- iOS simulator: both builds (optional and `AUTH_REQUIRED=true`) start with 0 errors. The mandatory build opens no car before sign-in.
- **Live server, read only:** `auth/username-availability` 200. `auth/me`, `auth/sessions`, `fleets/{id}`, `vehicles/search/`, `vehicles/{id}/`, `health/…/odometer` and `health/…/trips` answer `401 UNAUTHENTICATED` without a token.
- **Not tested:** registration, emailed codes and sign-in on the live server (no account was created), two real accounts side by side, a real phone, Android.

# Part 39 — Mandatory sign-in (2026-12-17)

- `flutter analyze lib test`: no issues. `flutter test -j 2`: **1437 passed**.
- iOS simulator, default build with existing data and no account: sign-in only, no car opened, no refused requests, 0 errors, the phone's data unchanged.
- **Not tested:** registration with an emailed code on the live server.
