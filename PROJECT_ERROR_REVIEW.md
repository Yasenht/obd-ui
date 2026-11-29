# Project error review

Review date: 29 November 2026

## Scope and verification

This review covers the Flutter frontend, its vehicle catalog, BLE command flow, health-record persistence, diagnostic analysis, and PDF/report paths. Findings below are based on the current workspace source; line numbers refer to this workspace revision. No application source was changed as part of this review. The workspace already contained uncommitted and untracked work.

Checks run:

- `flutter analyze`: passed, no issues reported.
- `flutter test`: passed, 143 tests.
- `flutter build bundle`: passed. This validates a Flutter asset/kernel bundle, not a platform-specific release build.

The findings are code-review findings, not claims that every problem was reproduced on a physical device. Existing passing tests do not cover all failure sequences described below. The actual backend, Bluetooth hardware, vehicle ECUs, OS printing and platform release builds were not tested. Backend contract compatibility and actual ECU support therefore remain unverified.

## Findings

### 1. High — A saved scan can contain MIL and readiness values from an earlier scan

- **Evidence:** `lib/controllers/app_controller.dart:1034-1037` starts `_refreshMilStatus()` without awaiting it; `:1049-1056` then saves the scan. `_persistDtcScan` reads `_lastMilStatus` at `:1913-1914` and writes it at `:1941-1948`. `_lastMilStatus` is a shared previous reading and is not cleared when a scan begins.
- **Trigger and impact:** If the new 0101 response has not arrived, fails, or is rejected due to another command being active, the newly saved session can inherit the last available MIL state, DTC count and readiness results from another scan. The historical record and subsequent health assessment/report may misrepresent when those values were measured.
- **Recommendation:** Capture a scan-specific 0101 result, await or explicitly record its absence, and persist only the result associated with that vehicle and session. Add tests for delayed, failed and out-of-order 0101 responses.

### 2. High — Out-of-order analysis responses can overwrite the current scan or vehicle state

- **Evidence:** `lib/controllers/app_controller.dart:1369-1404` starts asynchronous DTC analysis. On success, `:1388-1390` checks the vehicle ID but not the scan ID or generation; on failure, `:1397-1401` updates shared state without checking either. `_resetDtcAnalysis` at `:1408-1412` does not cancel or invalidate older jobs.
- **Trigger and impact:** Start two scans for the same vehicle before the first analysis completes, or switch vehicles before an older request fails. A late success can replace the newer scan's analysis; a late failure can clear the new vehicle's analysis or display an unrelated error. Matching codes may mask the problem; summary information can still belong to another response.
- **Recommendation:** Assign each analysis a vehicle and scan generation; apply success, error, loading and job state only when both are still current. Test reversed completion order and vehicle switching.

### 3. High — A new DTC report can contain freeze-frame codes from a previous scan

- **Evidence:** A Mode 02 scan sets both `_dtcCodes` and `_freezeFrameCodes` at `lib/controllers/app_controller.dart:1112-1115`. A subsequent Mode 03 scan replaces `_dtcCodes` and its timestamp at `:1034-1040`, but does not clear or associate `_freezeFrameCodes` with the new session. `buildReportData` includes both at `:1237-1244`.
- **Trigger and impact:** Run Mode 02, then Mode 03, then export. The report for the later scan can present old freeze-frame codes as if they were captured in that session.
- **Recommendation:** Store diagnostic results in a session-specific model and include freeze-frame data only when its provenance is known; otherwise mark it as belonging to a separate scan.

### 4. High — Missing readiness data can be represented as an empty readiness result

- **Evidence:** `lib/controllers/app_controller.dart:1945-1948` and `:2287-2290` store an empty `readinessIncomplete` list when MIL data is unavailable. The model always serializes that list (`lib/models/vehicle_health.dart:740-742`). The historical PDF treats a present empty list as no incomplete tests (`lib/screens/vehicle_diagnostic_history_screen.dart:278-280`, `lib/services/report_service.dart:373-378`).
- **Trigger and impact:** A scan without a valid 0101 readiness response is saved and later exported. The report can say there are no incomplete tests in the record rather than indicating readiness was not measured.
- **Recommendation:** Represent readiness availability separately from the list of incomplete tests, preserve it through serialization and display unknown as unknown. Test null, empty-but-measured and partially supported readiness.

### 5. High — A freeze-frame-only scan is treated as the current stored-DTC scan

- **Evidence:** `lib/controllers/app_controller.dart:1112-1114` assigns Mode 02 results to `_dtcCodes` and marks DTC as read. `_persistDtcScan` records the codes as a DTC observation at `:1959-1968`; the health analysis derives active codes from those observations (`lib/services/health_analysis_engine.dart:43-49`). The report labels `_dtcCodes` as detected faults (`lib/services/report_service.dart:391-410`).
- **Trigger and impact:** Perform the Mode 02 command after a stored-DTC scan. The application can replace the displayed current DTC set and update active/historical status using freeze-frame codes, even though the two operations represent different observations.
- **Recommendation:** Keep Mode 03 stored codes, freeze-frame observations and any pending/permanent codes separate, with their own timestamps and source. Only update current stored-code status from a valid corresponding scan.

### 6. High — Corrupt local history can be silently overwritten on the next save

- **Evidence:** `lib/history_repository.dart:14-24` returns an empty list after any decode error; `:44-49` then reads that list and writes the new record. Similarly, `lib/data/local_health_repository.dart:71-78` returns an empty list for malformed data, and `:175-195` saves a new scan from the decoded list.
- **Trigger and impact:** If a stored history JSON value becomes malformed or is incompatible with the parser, loading appears as empty history. A later save can replace the original stored value, making recovery harder and hiding the error from the user.
- **Recommendation:** Surface a recoverable storage error, retain the original value for recovery, and refuse destructive read-modify-write operations until corruption is handled. Add malformed-storage regression tests.

### 7. Medium — Registration accepts impossible make/model/year combinations

- **Evidence:** `lib/services/vehicle_catalog.dart:284-291` supplies one global year range. `lib/screens/home_screen.dart:1437-1442` validates that the year is in that global range, and `:1711-1721` shows the same years for every model with a warning that they are generic.
- **Trigger and impact:** Selecting any listed make and model allows any year from 1960 through the current year, even if that model was not produced then. Invalid combinations can be saved and used in image search. The UI acknowledges this limitation, but it does not meet the earlier requirement to prevent invalid combinations.
- **Recommendation:** Use a verified catalog or approved source with model-specific years and validate the exact combination on save. Do not infer production years from the current static catalog.

### 8. Medium — The compatibility decision relies solely on an unverified year cutoff

- **Evidence:** `lib/services/vehicle_catalog.dart:3-13` labels every vehicle through 2005 unsupported and every vehicle from 2006 onward supported; `lib/controllers/app_controller.dart:720-721` presents this as an OBD-II fact and blocks commands for older selections.
- **Trigger and impact:** Compatibility depends on more than a single global production-year threshold. The implementation can block an otherwise compatible vehicle or imply support for a newer incompatible vehicle. The repository does not establish this cutoff as a verified vehicle-specific rule.
- **Recommendation:** Describe the cutoff as an application policy if it is intentional, and base compatibility claims on verified market/vehicle information or an actual capability check. Review this rule with the project owner before changing it.

### 9. Medium — A failed in-flight analysis is not retried automatically during report preparation

- **Evidence:** `lib/controllers/app_controller.dart:1300-1323` waits for `_dtcAnalysisJob`, but calls `completeCodes` only when `job == null || _dtcAnalysis != null`. `_runDtcAnalysis` catches errors and sets `_dtcAnalysis` to null at `:1397-1401`.
- **Trigger and impact:** If the user requests a report while analysis is running and that job fails, the report does not make the missing-code completion attempt in that invocation. It prompts for an incomplete report or a later retry despite the completion method being available.
- **Recommendation:** After waiting for the current job, determine missing codes from the current session and attempt completion regardless of whether that job failed. Preserve the explicit incomplete-report choice if the retry fails.

### 10. Medium — Not all codes included in health report supplemental data receive explanations

- **Evidence:** `buildReportData` adds health DTC records and prior scans under supplemental data at `lib/controllers/app_controller.dart:1257-1265`, but report preparation and `reportAnalysisIncomplete` inspect only `_dtcCodes` (`:456-459`, `:1300-1333`). The PDF creates per-code explanation sections only for `data.dtcCodes` (`lib/services/report_service.dart:487-500`).
- **Trigger and impact:** A historical or additional health-record code differs from the current `_dtcCodes`. Its raw record may be printed in supplemental data, but the report neither requests nor labels its missing explanation in the per-code analysis section.
- **Recommendation:** Define whether the report is a single-session report or a vehicle-history report. For every included code, associate an explanation and its originating scan where available, and clearly mark unavailable explanations without reclassifying historical codes as current.

### 11. Medium — Saved MIL/analysis and report data can be inconsistent around first-connection scans

- **Evidence:** During first-connection scanning, `readDtc` calls `analyzeDtcCodes` with `scanId: null` (`lib/controllers/app_controller.dart:1059-1061`). The completed first-connection session is saved separately at `:2266-2300`, without a `dtcAnalysis` field; `_attachAnalysisToLatestDtcScan` is called only when `scanId != null` (`:1391-1395`).
- **Trigger and impact:** An analysis obtained during the initial connection scan is not attached to that saved first-connection session by this path. A historical export may need to request it again and cannot rely on the original analysis being present.
- **Recommendation:** Give the initial scan a stable session ID before analysis and attach the result to that exact persisted session, with vehicle/session checks and a retryable failure state.

### 12. Medium — Local health history is not the default source used by the server-record screen

- **Evidence:** `lib/controllers/app_controller.dart:32-42` defaults `healthRepository` to `LocalHealthRecordRepository` while also constructing a separate remote repository. `loadHealthData` reads the local/default `healthRepository` at `:1812-1819`; explicit remote operations use `remoteHealthRepository` at `:1554-1564`.
- **Trigger and impact:** Local scan/health state and server-stored records are separate sources in the default configuration. A locally saved scan should not be assumed to be remotely available until the explicit server save succeeds. Conversely, a server record does not automatically populate the local health assessment through the shown load path.
- **Recommendation:** Make the storage destination and sync state explicit in the UI; if unified history is required, implement and test a documented synchronization and conflict strategy. The code alone does not establish that a backend endpoint is missing.

### 13. Medium — Device response timeout can be accepted as a successful partial reply

- **Evidence:** `lib/ble_obd_service.dart:525-539` completes normally with any nonempty buffer when the timeout expires. The caller then receives that partial string at `:562-572`; `executeCommand` records success when `ObdParser.isError(response)` is false (`lib/controllers/app_controller.dart:762-765`).
- **Trigger and impact:** If a response starts but is truncated or its remaining frames arrive after the timeout, an incomplete response can be treated as a completed command. Depending on its contents and parser behavior, this risks a partial or empty diagnostic result being displayed or saved as successful.
- **Recommendation:** Track response completeness independently from content and return a distinct partial/timeout status; diagnostic parsers should reject incomplete frames. Test interrupted and delayed multi-frame responses against the actual adapter protocol.

### 14. Low — Health history truncates records in several views without an expansion control in those sections

- **Evidence:** `lib/screens/health_screen.dart:1273` shows at most 20 historical DTC records; `:1394` shows at most 10 maintenance entries; `:1730`, `:1774` and `:1792` cap visible sessions, raw records and unavailable-feature details.
- **Trigger and impact:** When these lists exceed their display limits, entries are omitted from those health-page sections. A separate remote history screen exists, but it is a separate source under the default configuration and does not by itself prove all local entries are accessible there.
- **Recommendation:** Provide pagination or a clearly labeled show-all action for each local list, and state when more entries exist.

### 15. Low — Missing historical timestamps are replaced by the current time

- **Evidence:** `lib/models.dart:56-65` assigns `DateTime.now()` if an inspection record's `createdAt` cannot be parsed; a generated current ID is also substituted when its ID is absent.
- **Trigger and impact:** An old malformed or incomplete history record can appear to have happened now and change sort order, rather than being identified as having an unknown timestamp.
- **Recommendation:** Preserve an explicit unknown/invalid timestamp or reject the record with a recoverable error; do not synthesize a diagnostic event time.

## Further verification recommended

- Exercise BLE timeout, disconnect, scan overlap, VIN retrieval and Mode 02 handling against representative adapters and vehicles; protocol behavior varies by firmware.
- Verify remote save, retrieval, authentication, error envelopes and identifier formats against the deployed backend. Mock tests cannot establish that the deployed service implements the assumed contract.
- Compare a real current and saved health record field by field with their generated PDFs, including many measurements and long multilingual descriptions. The PDF still uses Amiri rather than the requested Inter/Tajawal fonts (`lib/services/report_service.dart:91-101`).
- Test native preview/share/print and platform release builds. A successful bundle does not verify these platform integrations.
- Review the heuristic health scoring and fixed severity/confidence values with domain owners before relying on them for diagnostic decisions; this review does not validate their engineering accuracy.
