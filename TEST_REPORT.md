# Test Report

**Date:** 2026-12-01
**Environment:** macOS, Flutter 3.44.8 / Dart 3.12.2, PlatformIO 6.2.0 with `espressif32@5.2.0`.

**No Freematics device, vehicle or deployed backend was available.** Nothing in this report claims hardware, vehicle or live-backend verification.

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
