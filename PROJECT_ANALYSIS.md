# Project Analysis — DriveScope (obd-ui)

The analysis was done before implementation, on 2026-12-01, against commit `6c7ed1c`. The baseline at that point was: `flutter analyze` clean, 148 tests passing, and firmware that **did not compile**.

## 1. Existing project architecture

```
Flutter app (lib/)                          Freematics ONE+ (Freematics-master/firmware_v5/telelogger)
 ├ main.dart → MainShell (5 tabs, IndexedStack)   ├ loop(): process() → processOBD / GPS / MEMS / storage
 ├ controllers/app_controller.dart (≈2.8k LOC,    ├ processBLE(): ASCII command handler (BLE GATT ABF0/FFE1/FFE2)
 │   single ChangeNotifier via AppScope)          ├ telemetry task: Wi-Fi/cellular → hub.freematics.com
 ├ ble_obd_service.dart (BLE transport)           └ FreematicsPlus lib: COBD (STM32 co-processor, ELM-like),
 ├ obd_protocol.dart (ELM/Freematics parsing)         BLE SPP server, GNSS, MEMS
 ├ data/ (local + remote health repositories)
 ├ services/ (DTC analysis API, health engine,    Backend (separate project): https://backend-obd.onrender.com/api
 │   PDF report, vehicle API, catalog, images)     ├ POST /sendcoomend, POST /analyze/dtc (Gemini, server-side)
 ├ models/ (vehicle_health, dtc_analysis, …)       ├ /vehicles (register/search/telemetry)
 └ screens/ widgets/ theme/                         └ /health/vehicles/{id}/… (scans, profile, dtcs, sensors, maintenance)
```

* **State management:** a single `AppController` (ChangeNotifier) exposed through `AppScope` (InheritedNotifier).
* **Persistence:** `SharedPreferences` only. This covers inspection history (100 records), the health record (100 sessions, 4000 readings per vehicle), theme and vehicle catalog selection.
* **UI:** Arabic only, with hard-coded strings and no l10n system. The locale is fixed to `ar` with RTL. Material 3 with light and dark themes.

## 2. Technologies and dependencies

| Area | Details |
|---|---|
| App | Flutter 3.44 / Dart 3.12 |
| Packages | `flutter_blue_plus` 2.3.12, `shared_preferences` 2.5.3, `http` ^1.2, `intl` 0.20.2, `permission_handler` ^12, `pdf` ^3.13, `printing` ^5.15 |
| Firmware | Arduino-ESP32 on PlatformIO (`espressif32`, unpinned), FreematicsPlus library |
| Backend | Node/Express service (separate repo), called over HTTPS JSON; Gemini runs behind it |

## 3. Existing functionality (as found)

* **BLE device handling**
  * BLE scan, connect, service discovery and ABF0/FFE1/FFE2 setup; `ATE0`/`ON` initialisation.
  * Manual command terminal and a BLE debug log in Settings.
* **DTC reading and analysis**
  * DTC read via firmware `03`, falling back to `DTCS?`; local decoding.
  * Backend analysis through `/api/analyze/dtc`, with fault detail screens.
* **Freeze frame:** the `02` command (see the issues below).
* **Status readings:** MIL from `0101` and VIN from the `VIN` command.
* **Live data**
  * Four values (RPM, speed, coolant, battery) refreshed every 5 s.
  * STFT/LTFT fuel trims on demand.
* **Vehicle management:** register, search and select vehicles on the backend, plus a local make/model/year catalog.
* **Local health record:** scan sessions, DTC timeline, sensor series, maintenance/repair log with before/after verification, and a deterministic local health score with coverage and confidence.
* **Remote health:** remote health record screen and remote diagnostic history (paged), with re-analysis of saved scans.
* **PDF diagnostic report:** Arabic shaping, share and print.
* **First-connection automatic read-only scan.**

## 4. Working features
BLE connect, DTC read on firmware that has the DTC patch, DTC analysis API, vehicle registration and search, local health score and timeline, maintenance log, PDF generation, theming. All of these are covered by 148 passing tests.

## 5. Features requiring improvement

| Feature | Problem |
|---|---|
| BLE transport | No queue: concurrent commands threw "another command in progress". |
| BLE transport | Quiet-timer framing. |
| BLE transport | A partial reply at timeout was returned as success. |
| BLE transport | No auto-reconnect, no adapter-state handling, and no firmware detection. |
| Freeze frame | Firmware `02` returned a copy of the Mode 03 list. The app showed it as freeze-frame codes and **overwrote the current DTC list** with it. |
| MIL/readiness decoding | Byte B "supported" bits were treated as "incomplete". |
| MIL/readiness decoding | Byte C was shifted by one bit (EVAP shown as secondary air, and so on). |
| MIL/readiness decoding | Firmware `0101` returns byte A only, so readiness was never available on device. |
| Live data | Only 4 PIDs, fixed 5 s interval. |
| Live data | No supported-PID discovery and no min/max/avg. |
| Live data | No stale-data marking and no recording. |
| Diagnostics coverage | Mode 03 only: no pending, permanent or per-ECU attribution. |
| Diagnostics coverage | Firmware keeps at most 6 codes from one ECU. |
| System status | ABS/SRS/TCM/BCM were hard-coded as unreachable. |
| System status | Coverage was not explained per system. |
| Error handling | Raw technical strings, with no error classification. |
| Vehicle selection | Not persisted: it had to be re-selected after every restart. |
| Vehicle selection | No device ↔ vehicle association. |

## 6. Missing features (against `improvement.md`)
* **Diagnostics:** comprehensive multi-mode scan with progress; ECU discovery; real Mode 02; Mode 06/07/0A; UDS.
* **Fault lifecycle:** odometer at detection, recurrence, return after clearing.
* **Odometer:** no odometer handling or source tracking.
* **Analysis and reporting:**
  * multi-session AI analysis (only a placeholder service);
  * backend health score;
  * a Vehicle Health Baseline;
  * report types beyond the single DTC report.
* **Maintenance and tracking:** maintenance schedule and intervals, notification center, trip logging.
* **Screens:** device management, vehicle systems, live data dashboard.
* **Backend client:** offline outbox and retries for backend submissions.
* **Required documentation files** listed in §22.

## 7. Duplicate implementations (documented — consolidation proposed, nothing deleted)

| Duplication | Where | Consolidation strategy |
|---|---|---|
| Two Home layouts in one class | `HomeScreen(temporary:true)` vs the dashboard | Keep the dashboard as the main entry point. Move the catalog card, VIN card and manual lookup into Settings or Vehicle. Delete the temporary layout **only with your approval**. |
| History surfaces (4) | History tab (command log); `VehicleDiagnosticHistoryScreen` (remote scans); Health "scan sessions" (local); `VehicleHealthRecordScreen` scans section | One "Diagnostic sessions" view that merges local and remote sessions with a source badge. Keep the command log as a technical log in Settings. |
| Two health record views | Health tab (local) and `VehicleHealthRecordScreen` (remote) | One view with a source toggle, backed by a single repository interface. |
| Three PDF entry points | Faults, Health, record details (same dialog, copy-pasted) | Extract a single report action and dialog into the Reports Center (§16.9). |
| DTC rendering ×3 | `_FaultTile`, `_DtcFaultCards`, record-details `ExpansionTile` | One `FaultCard` widget. |
| Two vehicle searches and two make/model pickers | `_VehicleSelectionSheet` and `_VehicleDetailsCard` | Keep the sheet. Make the card reuse it. |
| PID metadata/decoding duplicated | `ObdParser.pidMetadata` switch and `parsePid` switch | **Done:** consolidated into `obd_pid_catalog.dart`, which both now use. |
| Two maintenance concepts risked | repair log vs schedule | **Avoided:** the schedule's "mark serviced" writes into the existing `MaintenanceRecord` history. |
| Three analysis UIs | generic `/sendcoomend`, DTC analysis, placeholder record AI | Keep the first two. Replace the placeholder with the multi-session analysis screen. |

## 8. Identified technical issues (pre-existing)

| # | Severity | Issue | Status |
|---|---|---|---|
| T1 | Critical | Firmware does not compile (`OBD.h` missing comma) | Fixed |
| T2 | High | Freeze frame `02` misrepresents the DTC list and overwrites `_dtcCodes` | Fixed (app); legacy command kept for compatibility |
| T3 | High | Readiness bits decoded incorrectly | Fixed, and tests corrected |
| T4 | High | Firmware `01xx` returns a fabricated `0` for never-read PIDs | Fixed (firmware) |
| T5 | High | Nested OBD transaction from `idleTasks()` → `processBLE()` → `readPID` | Fixed (deferral) |
| T6 | High | BLE replies longer than MTU−3 silently truncated | Fixed (chunking) |
| T7 | Medium | `CLink_UART::receive` uses `unsigned char` (overflow > 255 B) and misses a split `\r>` | Fixed |
| T8 | Medium | No command queue: commands fail when another is running | Fixed |
| T9 | Medium | Partial BLE reply treated as success on timeout (PROJECT_ERROR_REVIEW #13) | Fixed |
| T10 | Medium | `_refreshMilStatus` not awaited / race (PROJECT_ERROR_REVIEW #1) | Mitigated: low-priority queued command. Still fire-and-forget by design. |
| T11 | Medium | DTC clear allowed while moving | Fixed: app and firmware guards |
| T12 | Medium | No auth on any backend endpoint | Documented in BACKEND_API_REQUIREMENTS.md (backend scope) |
| T13 | Low | Selected vehicle not persisted | Fixed |
| T14 | Low | Pushed Home page calls `MainShell.maybeOf` (null) → tab switch no-op | Open (UI cleanup with consolidation) |
| T15 | Low | Fault detail labels show raw English API keys | Open |
| T16 | Low | macOS release entitlements lack `network.client` | Open (desktop not a target) |

## 9. Bluetooth communication status

Before this work:
* The link is **BLE**, not Bluetooth Classic: service `ABF0`, write characteristic `FFE1`, notify characteristic `FFE2`.
* It ran ASCII v1 commands with no versioning and no tags.
* Responses were framed with a quiet timer, and there was no reconnect.

After this work: see BLUETOOTH_PROTOCOL_SPECIFICATION.md. The changes are a priority queue, `\r` framing, tags, a v2 handshake, auto-reconnect with backoff, adapter on/off handling, a vehicle-link state separate from the BLE state, and link statistics.

## 10. Firmware architecture and capabilities
See FIRMWARE_MODIFICATIONS.md §1 and DEVICE_CAPABILITIES.md.

## 11. Hardware limitations
See DEVICE_CAPABILITIES.md §5. In short:
* Generic OBD-II only reaches emission-related ECUs.
* J1850 is not supported.
* Commands are limited to 20 bytes.
* There is no PSRAM in this build.
* Standby restarts the device.

## 12. Proposed implementation plan
See IMPLEMENTATION_PLAN.md.

## 13. Potential risks
* **No hardware or vehicle access during development.** All device behaviour is simulated or compile-verified only. In particular, `ATH1`/`ATDPN`/multi-PID/`ATSH` behaviour of the co-processor is unverified.
* **Backend endpoints for the new features do not exist yet.** The app degrades gracefully: data is kept locally and queued.
* **`app_controller.dart` keeps growing.** Mitigated by moving new domains into separate controllers (maintenance, trips, baseline, notifications).
* **Generic thresholds.** Local alert thresholds are generic safety guards and are labelled as such, not as vehicle-specific normal ranges.

## 14. Recommended additional features
See FEATURE_RECOMMENDATIONS.md.
