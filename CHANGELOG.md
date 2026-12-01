# Changelog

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
