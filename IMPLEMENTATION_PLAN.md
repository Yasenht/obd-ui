# Implementation Plan and Status

Status legend:
- ✅ done (implemented and covered by software tests)
- 🟡 partial
- ⏳ not done
- 🔒 blocked by an external dependency (backend, hardware or vehicle)

Software tests here are unit, widget and simulation tests. "Verified on hardware" is **never** claimed: no device or vehicle was available.

## Strategy

1. **Fix what exists before adding anything.** This covers the firmware build, transport, framing, the readiness decoder, the freeze-frame misuse and fabricated values.
2. **Keep one implementation per concern.** Extend the existing services and models (`BleObdService`, `ObdParser`, `DiagnosticScanSession`, `DtcRecord`, `MaintenanceRecord`, `HealthRecordRepository`) instead of adding parallel ones.
3. **Put each new domain in its own module.** Each module (scan, maintenance plan, notifications, trips, baseline, backend client) gets its own model, store, controller and screen. All are owned by `AppController`, so the 2.8k-line controller does not absorb them.
4. **Version the firmware protocol and keep it backward compatible.** The new app still runs against v1 firmware in legacy mode.
5. **Use backend features only through documented contracts.** Unavailable endpoints degrade to local data plus an offline outbox, and are never simulated.

## Phases

| Phase | Scope | Priority | Depends on | Status |
|---|---|---|---|---|
| 1 | Existing project analysis | P0 | — | ✅ `PROJECT_ANALYSIS.md` |
| 2 | Firmware and Bluetooth analysis | P0 | — | ✅ `DEVICE_CAPABILITIES.md` |
| 3 | Technical assessment and planning | P0 | 1, 2 | ✅ this file |
| 4 | Fixes to existing functionality: BLE queue and framing, reconnect, readiness decoding, freeze frame, PID catalog consolidation, error classification, vehicle persistence | P0 | 3 | ✅ |
| 5 | Firmware v5 changes: compile fix, BLE v2, read-only passthrough, safety guards, link fixes | P0 | 3 | ✅ compile-verified; 🔒 hardware validation |
| 6 | Vehicle diagnostics: comprehensive scan, ECU discovery, DTC states 03/07/0A, real freeze frame, Mode 06, experimental UDS, system classification | P0 | 4, 5 | ✅ simulated; 🔒 vehicle validation |
| 7 | Vehicle health history: extended sessions, fault lifecycle (odometer, recurrence, return after clearing), user notes | P1 | 6 | ✅ |
| 8 | Live data: dynamic PIDs, tiered and batched polling, stats, stale detection, favorites, recording | P1 | 4, 5 | ✅ |
| 9 | Maintenance center, notifications, trips | P1 | 7, 8 | ✅ |
| 10 | Vehicle Health Baseline (collection, operating conditions, local preliminary comparison) and health score integration | P1 | 8 | ✅ collection and UI; 🔒 backend baseline and score |
| 11 | Backend integration: API client, offline outbox, multi-session aggregation, `BACKEND_API_REQUIREMENTS.md` | P1 | 7–10 | ✅ client and documentation; 🔒 endpoints not deployed |
| 12 | PDF reporting: report types, selection of included information, VIN masking, preview/print/share | P2 | 6, 7, 11 | ✅ (visual inspection on device pending) |
| 13 | UI: scanner, systems, live, device, maintenance, notifications, trips, baseline, AI analysis, reports, sync, dashboard summary and tools hub, server score card | P1 | 6–12 | ✅ |
| 14 | Testing and optimization | P0 | all | ✅ software tests; 🔒 hardware, vehicle and backend tests |
| 15 | Final documentation | P0 | all | ✅ |

## Deliberately deferred (needs your decision or external work)

- **Removing duplicate screens.** Consolidation strategies are listed in `PROJECT_ANALYSIS.md §7`. Nothing was deleted without approval.
- **Flashing the firmware.** This needs your approval and a backup first; see `FIRMWARE_MODIFICATIONS.md §22`.
- **Pinning `platform = espressif32@5.2.0` in `platformio.ini`.** This is recommended but has not been applied.
- **Backend endpoints, authentication and database.** These are out of scope; see `BACKEND_API_REQUIREMENTS.md`.

## Risks and mitigations

| Risk | Mitigation |
|---|---|
| The co-processor rejects `ATH1`, `ATDPN`, multi-PID requests or `ATSH`. | Every path has a fallback: no headers, single PIDs, "protocol unknown", UDS skipped. Each step's status is recorded in the session. |
| Bus or BLE congestion. | Priority queue with caps. Live polling pauses during scans. Batched PIDs. Firmware deferral with `ERR:BUSY`. |
| Misleading health claims. | Unsupported systems are never shown as "noFaults". The health score is local and informational, with confidence and coverage. Thresholds are labelled as generic. |
| Data loss when offline. | Local repositories are the primary store; a persistent outbox handles backend submissions. |

## Final implementation summary (§22)

### Modified files (21)
| Area | Files |
|---|---|
| Firmware | `Freematics-master/firmware_v5/telelogger/telelogger.ino`, `Freematics-master/libraries/FreematicsPlus/FreematicsPlus.cpp`, `…/utility/OBD.h`, `…/utility/ble_spp_server.c`, `…/utility/ble_spp_server.h` |
| Transport and protocol | `lib/ble_obd_service.dart`, `lib/obd_protocol.dart` |
| State | `lib/controllers/app_controller.dart` |
| Data and models | `lib/models/vehicle_health.dart`, `lib/data/health_record_repository.dart`, `lib/data/local_health_repository.dart`, `lib/data/remote_health_repository.dart` |
| Services | `lib/services/report_service.dart` |
| UI | `lib/screens/faults_screen.dart`, `lib/screens/health_screen.dart`, `lib/screens/home_screen.dart`, `lib/screens/home_widgets/home_sections.dart`, `lib/widgets/common.dart` |
| Tests (expectations corrected or fakes updated) | `test/mil_status_test.dart`, `test/widget_test.dart`, `test/vin_registration_test.dart` |

### New files
* **Protocol:** `lib/obd_pid_catalog.dart`, `lib/obd_frames.dart`.
* **Models:** `diagnostic_scan`, `odometer`, `live_sample`, `live_value`, `maintenance_plan`, `vehicle_notification`, `trip`, `baseline`, `backend_analysis`.
* **Services:**
  * `diagnostic_scan_service`, `operating_condition`
  * `maintenance_planner`, `maintenance_center_controller`
  * `local_alert_rules`, `notification_center`
  * `trip_recorder`, `trip_log_controller`
  * `baseline_collector`, `baseline_controller`
  * `health_backend_api`, `multi_session_aggregator`
* **Data:** `maintenance_plan_store`, `trip_store`, `baseline_store`, `pending_submission_queue`.
* **Screens and widgets:**
  * `diagnostic_scanner_screen`, `vehicle_systems_screen`, `device_management_screen`, `diagnostic_common`
  * `live_data_screen`, `maintenance_center_screen`, `notifications_screen`, `trips_screen`, `baseline_screen`
  * `ai_analysis_screen`, `reports_center_screen`, `report_preview`, `sync_status_screen`
  * `home_widgets/vehicle_overview`, `widgets/live_gauge`, `widgets/remote_health_score_card`
* **Tests:** 24 new test files.
* **Docs:** the 9 Markdown deliverables.

### Fixed functions
* **Firmware:** `CLink_UART::receive`, `processBLE` (now `bleHandleCommand`), the `01xx` handler, `ble_send_response`.
* **App parsing:** `ObdParser._decodeReadiness`, `ObdParser.parsePid` (no fabricated byte B), `ObdParser.isError`.
* **App diagnostics:** `AppController.readDtcFreezeFrame` (no longer overwrites DTCs), `AppController.clearFaultCodes` (moving guard, clear event).
* **App transport:** `BleObdService.sendCommand` (queue, framing, partial replies).

### Improved functions
* `AppController`: `readDtc` (v2 per-ECU 03/07/0A path), `_liveTick` (tiered dynamic PIDs), `_persistDtcScan` (states, odometer, details, alerts), `_performFirstConnectionScan` (comprehensive scan on v2), `generateReportPdf` (typed options), `saveLatestHealthScanToServer` (specific scan, offline retry).
* Repositories: `recordDtcObservation` (lifecycle fields).
* Firmware: `DTCCLR` (safety guard).

### Reused existing functions and models
`MaintenanceRecord` and `addMaintenanceRecord` (the maintenance plan writes into them), `DiagnosticScanSession`, `DtcRecord`, `HealthRecordRepository`, `ObdParser` (`parseMilStatus`, `parseVin`, `parsePlainVin`, `hexBytes`, frame merging), `DtcAnalysisService` (analysis of all codes), `RemoteHealthRecordRepository.saveScanConfirmed` (outbox scan sender), `DiagnosticReportService` (extended, not duplicated), and the common widgets and theme.

### Duplicate implementations identified
See `PROJECT_ANALYSIS.md §7`. PID metadata is consolidated. The duplicate screens are documented, with nothing deleted.

### Feature status

| Category | Features |
|---|---|
| Fully implemented (software-tested) | BLE v2 transport; comprehensive read-only scan; DTC states and lifecycle; real freeze frame; readiness; system classification; live dashboard; maintenance center; notifications; trips; baseline collection; typed PDF reports; dashboard and tools hub; outbox; multi-session request flow |
| Firmware modifications | See `FIRMWARE_MODIFICATIONS.md` (compile-verified only) |
| Backend-dependent | Multi-session AI results; server health score; baseline generation and deviations; backend notifications; persistence of trips, odometer, plan, capabilities and recordings on the server (see `BACKEND_API_REQUIREMENTS.md`) |
| Needs manufacturer-specific data | ABS/SRS/ESC/EPS/TPMS/BCM DTCs; transmission data; tyre pressure; wheel speeds; odometer on most vehicles (PID A6 is rare) |
| Needs physical testing | Everything BLE- and vehicle-facing (`TEST_REPORT.md §7`) |

### Not implemented, and why
| Item | Reason |
|---|---|
| On-device trip log retrieval over BLE | Needs a new firmware file-transfer protocol (`FEATURE_RECOMMENDATIONS.md` #1) |
| GPS track in trips | App-side GNSS polling not added (#2) |
| Mode 05 decoding, and Mode 06 unit scaling | Low value on CAN vehicles; needs the UASID table (#7) |
| English localization | Would be an architectural change; to be discussed (#12) |
| Removal of duplicate screens | Needs your approval |
| OS push notifications and background monitoring | Needs a new plugin and background modes (#4) |

### Remaining technical limitations
See `DEVICE_CAPABILITIES.md §5` and `TEST_REPORT.md §4–5`.
