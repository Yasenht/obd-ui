# Implementation Progress

This file tracks two specifications:

- **Part 1** — every requirement in `Improve_Freematics_Firmware.md` (the "spec" below), section by section.
- **Part 2** — every requirement in `AI_VEHICLE_ASSISTANT_REQUIREMENTS.md` (see the end of this file).

**Status values**

| Status | Meaning |
|---|---|
| **Pending** | Not started. |
| **In Progress** | Being worked on. |
| **Implemented** | Code or document written, but no automated test covers it. |
| **Tested** | Implemented, and covered by a test or compile that passes here (see Evidence). |
| **Requires Hardware Testing** | Implemented and tested in software, but only a real device or vehicle can confirm it. |
| **Blocked** | Cannot be done here. The reason is given in Evidence. |

No requirement is marked done without evidence: a file and function, a test name, a build log, or a document section.

Last updated: final audit (all requirements reviewed against the specification; tests rerun)

---

## §2 Mandatory development rules

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| R2.1 | Analyse the app and firmware before modifying them | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §2–§8 (app, telelogger, FreematicsPlus library and co-processor link analysed before any change) |
| R2.2 | Do not delete any file, function, command, service, library or feature without approval | Implemented | Nothing deleted: `git diff --diff-filter=D` lists no file; diff review shows no removed function or command (only `COBD::init` gained a defaulted parameter and the UDS ATDPN check was replaced). The 5.1.0 source is kept in git and as a rollback image |
| R2.3 | Do not remove or disable working functionality | Tested | All 5.1.0 BLE commands still dispatched unchanged; `COBD::init()` without options unchanged (test `legacy_init_unchanged_for_can_vehicle`); first boot attempt is still the 5.1.0 automatic search; all 431 pre-existing Flutter tests pass unmodified (464 total) |
| R2.4 | Do not break vehicles that already work | Requires Hardware Testing | Simulation: CAN vehicle connects in the first attempt, 695 ms (`boot_round_on_can_vehicle_connects_and_remembers_protocol`); cached protocol first on later boots. Real-vehicle regression = TEST_REPORT.md §13 R2 |
| R2.5 | No duplicate functions or services | Implemented | No parallel implementations: detection uses `COBD::init` (extended) via `COBD::detectProtocol`; app CAN-bus logic consolidated into one `sessionBusFromProtoFields` (was duplicated in two places); parsers reuse `FirmwareInfo.parseFields`. Checked: no other protocol-name or device-id masking helper in lib/ |
| R2.6 | Extend existing functions instead of duplicating them | Implemented | Extended: `COBD::init` (options), `CLink_UART::receive` (idle callback), `PROTO?`/`STAT?`/`CAP?` (fields), `DeviceRuntimeStatus`, `FirmwareInfo`, device management screen, `_observeVehicleLink`, `diagnostic_scan_service` |
| R2.7 | No unnecessary firmware rewrite | Implemented | telelogger.ino: main loop, tasks, telemetry and storage untouched; only the two `obd.init()` call sites, the recovery call site, setup hooks and the BLE dispatcher changed (+700 additive lines, see FIRMWARE_MODIFICATIONS.md §30–§32) |
| R2.8 | Do not replace working libraries without approval | Implemented | No library replaced or added; bundled FreematicsPlus extended additively; platform unchanged (FIRMWARE_MODIFICATIONS.md §34) |
| R2.9 | No unnecessary architectural changes | Implemented | Same architecture: engine lives in telelogger around the existing COBD; BLE protocol stays v2; app adds one model file and one card inside the existing screen/controller/service structure |
| R2.10 | Keep app ↔ firmware backward compatibility | Tested | New app + 5.1.0: tests `firmware 5.1.0: no detection commands are sent`, `firmware 5.1.0 asks for the update…`; old app + 5.2.0: additive fields only, test `STAT? DET and PROTO` parses old and new STAT?; BLUETOOTH_PROTOCOL_SPECIFICATION.md §10 |
| R2.11 | Document all modifications | Implemented | FIRMWARE_MODIFICATIONS.md Part 2, BLUETOOTH_PROTOCOL_SPECIFICATION.md §8.7, PROTOCOL_COMPATIBILITY_MATRIX.md, PROTOCOL_DETECTION_ANALYSIS.md, TEST_REPORT.md Part 2, CHANGELOG.md, DEVICE_CAPABILITIES.md §2 |
| R2.12 | Do not claim a protocol is supported unless verified | Implemented | PROTOCOL_COMPATIBILITY_MATRIX.md: no protocol in the hardware-verified class; every protocol marked 'Implemented but Requires Physical Testing' or lower; DEVICE_CAPABILITIES.md §2 corrected (no longer says 'Supported (auto-detected)'); app labels KW1281 'تجريبي — غير متحقق منه' |

## §3 Root-cause investigation

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| R3.1 | Analyse existing protocol detection and initialization in the app and firmware | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §3 (COBD::init, CLink_UART::receive, telelogger initialize()/process(), app STAT?/PROTO? handling) |
| R3.2 | Evaluate each candidate cause listed in §3 (23 items) | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §4: all 23 causes, each with verdict and evidence level |
| R3.3 | Review the full flow: ECU → interface → firmware → BLE → app | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §2 layer table (ECU → K-Line/CAN → STM32 co-processor → UART → ESP32 → BLE → app) |
| R3.4 | Identify the responsible layer where the evidence allows | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §4.1: ESP32-side init logic (1 s probe, abort-on-retry, stale reply, constant ATZ); reproduced by `firmware_tests` test `legacy_init_fails_on_5baud_kline_without_progress_text` |
| R3.5 | No random fixes | Implemented | Every library change traces to a §4 cause (see `PROTOCOL_DETECTION_ANALYSIS.md` §9) |

## §4 Volkswagen Golf Mk4 2002

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| R4.1 | Investigate ISO 9141-2 | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §5 (5-baud to 0x33, key bytes 08 08 / 94 94, W1–W5 timing) |
| R4.2 | Investigate ISO 14230-4 KWP2000 | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §5 (KWP 5-baud and fast init, key bytes, P3max) |
| R4.3 | Investigate K-Line communication | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §5, §6 (pin 7, co-processor-only K-Line, radio-harness wiring) |
| R4.4 | Investigate 5-baud initialization | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §4 causes 5, 8, 14, 17 (5-baud timing vs 1 s probe) and §5 |
| R4.5 | Investigate fast initialization | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §4 cause 6 and §5 |
| R4.6 | Investigate Volkswagen-specific protocols | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §5 (KW1281 on 0x01, VAG KWP2000 on later ECUs) |
| R4.7 | Investigate VAG KW1281 | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §5, §6 (co-processor enum 0x10; vendor sample only, no PID mapping) |
| R4.8 | Investigate Volkswagen KWP2000 | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §5 |
| R4.9 | Investigate manufacturer-specific ECU addressing | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §5 (0x33 functional vs 0x01 engine / 0x17 cluster) |
| R4.10 | Investigate legacy VW diagnostic requirements | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §5 (EOBD dates, diesel 2003/2004, KW1281-only ECUs) |
| R4.11 | Do not assume CAN; do not assume one protocol for every Mk4 | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §5: no single protocol assumed; candidate order tries CAN then K-Line |
| R4.12 | Distinguish standard OBD-II/EOBD from VW-specific diagnostics | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §5 table separates EOBD (0x33) from VW-specific (KW1281/KWP on module addresses) |
| R4.13 | Assess manufacturer-specific support with the real ONE+ Model B capabilities | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §6 (ONE+ Model B: STM32 co-processor owns K-Line and CAN; ESP32 cannot bit-bang K-Line) |
| R4.14 | Document any extra hardware, library or protocol needs | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §6, §11 |
| R4.15 | Treat the Golf Mk4 2002 as the priority test case | Requires Hardware Testing | Golf case drives the K-Line timing and order (`utility/obd_detect.h`), simulated by `golf_like_kline_car_found_by_first_full_round`; step-by-step vehicle procedure TEST_REPORT.md §13 R1; log interpretation PROTOCOL_DETECTION_ANALYSIS.md §10.5 |

## §5 Protocol coverage and hardware verification

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| R5.1 | SAE J1850 PWM | Blocked | No J1850 PWM transceiver on the ONE+ Model B and no J1850 in the co-processor API. Impact: pre-2008 Ford PWM vehicles cannot be read. Solution: external J1850 interface (Requires Additional Hardware). Reported as `NOTSUP` by PROTOS?, rejected by PROTO= (test `manual_selection_validation_and_persistence`); PROTOCOL_COMPATIBILITY_MATRIX.md §4 |
| R5.2 | SAE J1850 VPW | Blocked | As R5.1 for J1850 VPW (GM/Chrysler) |
| R5.3 | ISO 9141-2 | Requires Hardware Testing | Explicit ISO 9141-2 attempt with 6 s probe, recovery, compat pass; tests `new_init_connects_5baud_kline_without_progress_text`, `detect_golf_like_iso9141_when_auto_search_skips_kline`; matrix §2 |
| R5.4 | ISO 14230-4 KWP2000, 5-baud init | Requires Hardware Testing | KWP2000 5-baud attempt (6 s); matrix §2; library tests |
| R5.5 | ISO 14230-4 KWP2000, fast init | Requires Hardware Testing | KWP2000 fast attempt (3 s); matrix §2; `candidates_full_round_order`, `options_for_passes` |
| R5.6 | ISO 15765-4 CAN 11-bit 500k | Requires Hardware Testing | CAN 11/500 explicit attempt + cache; `boot_round_on_can_vehicle_…`; matrix §1 |
| R5.7 | ISO 15765-4 CAN 29-bit 500k | Requires Hardware Testing | CAN 29/500; `detect_auto_search_resolves_protocol_number`; matrix §1 |
| R5.8 | ISO 15765-4 CAN 11-bit 250k | Requires Hardware Testing | CAN 11/250 (enum 9); `protocol_from_description_is_numbering_independent`; matrix §1 |
| R5.9 | ISO 15765-4 CAN 29-bit 250k | Requires Hardware Testing | CAN 29/250 (enum 8); same test; matrix §1 |
| R5.10 | Investigate ISO 14229 UDS | Requires Hardware Testing | Investigated: existing read-only UDS subset (19 01, 19 02, 22; 7E0–7E7) kept; 11-bit gate fixed (ATDP text); matrix §5 |
| R5.11 | Investigate ISO 15765-2 ISO-TP | Implemented | Investigated: ISO-TP is done by the co-processor; app reassembles headered multi-frame replies (`obd_frames.dart`); unchanged; matrix §5 |
| R5.12 | Investigate manufacturer-specific protocols | Implemented | Investigated: manufacturer protocols need OEM addressing/services not exposed by the co-processor; documented in matrix §3 and DEVICE_CAPABILITIES.md §3 |
| R5.13 | Investigate VW Group legacy protocols | Implemented | Investigated: VW legacy = KW1281 and VW KWP2000 at module addresses; PROTOCOL_DETECTION_ANALYSIS.md §5, matrix §3 |
| R5.14 | Investigate VW KW1281 | Requires Hardware Testing | Experimental manual KW1281 option (`PROTO=10`, init + 010D, never automatic); co-processor behaviour undocumented; matrix §3 |
| R5.15 | Investigate VW KWP2000 | Blocked | VW KWP2000 at address 0x01 needs physical-address init (e.g. `ATIIA 01`) whose support by the closed co-processor is undocumented. Impact: no VW-specific data. Solution: confirm co-processor support (Freematics) or add a K-Line transceiver + stack; matrix §3 |
| R5.16 | Investigate extended ECU diagnostics | Implemented | Investigated: extended ECU diagnostics need OEM data/gateways; existing read-only UDS subset is the extent; DEVICE_CAPABILITIES.md §3 rows ABS/SRS/…; matrix §5 |
| R5.17 | Investigate manufacturer-specific CAN and K-Line | Implemented | Investigated: only one K-Line (pin 7) and one CAN (6/14); no L-line, SW-CAN or MS-CAN; PROTOCOL_DETECTION_ANALYSIS.md §6 |
| R5.18 | Verify ONE+ Model B hardware, transceiver, co-processor, library and firmware capabilities | Implemented | From source and vendor material (not measured): transceivers and protocols owned by the STM32 co-processor, ESP32 has no K-Line access, no J1850; PROTOCOL_DETECTION_ANALYSIS.md §2, §6; matrix. Runtime co-processor command support is logged per attempt (DETLOG `X=`) for hardware confirmation (TEST_REPORT.md §12 H3) |
| R5.19 | Do not advertise unsupported protocols as working | Tested | PROTOS? lists J1850 under NOTSUP and flags KW1281 experimental; app selector shows only `M` protocols (test `lists supported protocols…`); docs claim no hardware verification |
| R5.20 | Explain each unsupported protocol and what it would need | Implemented | PROTOCOL_COMPATIBILITY_MATRIX.md §3–§4 (cause, impact, required hardware/firmware) and app note under the selector |

## §6 Automatic protocol detection

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| R6.1 | Check the diagnostic interface is available | Requires Hardware Testing | `COBD::init` fails with NO_ADAPTER when ATZ is unanswered and `detectProtocol` stops the round; engine test `co_processor_not_answering` (telelogger `detRun`) |
| R6.2 | Verify vehicle communication can be initialized | Requires Hardware Testing | Each attempt = ATZ/ATE0/ATH0/ATSP + validated 0100; `detRun()` in telelogger.ino; engine test `boot_round_on_can_vehicle_connects_and_remembers_protocol` |
| R6.3 | Use the previously successful protocol for the vehicle | Requires Hardware Testing | NVS key `OBD_PLAST` saved by `detConnected()`, tried first by `obdBuildCandidates`; engine test `next_boot_uses_remembered_protocol_first` |
| R6.4 | Try supported protocols with their proper init procedures | Requires Hardware Testing | Full round: cached → AUTO → CAN 11/500, 29/500, 11/250, 29/250 → KWP fast → KWP 5-baud → ISO 9141-2 (+ K-Line compatibility pass); engine test `golf_like_kline_car_found_by_first_full_round` |
| R6.5 | Apply protocol-specific timing and timeouts | Requires Hardware Testing | Per-protocol `probeTimeout`/`retryDelay`/`recoveryMs` in `utility/obd_detect.h`; host test `new_init_connects_5baud_kline_without_progress_text` |
| R6.6 | Validate ECU responses | Requires Hardware Testing | `obdReplyHasPid` (hex-only, PID echo, minimum bytes); tests `validate_positive_response`, `invalid_and_checksum_replies` |
| R6.7 | Retry failed initialization where appropriate | Requires Hardware Testing | Per-protocol attempts with `retryMask`; scheduler repeats rounds (`detDue`); engine test `schedule_short_rounds_and_full_round_backoff` |
| R6.8 | Move safely to the next protocol on failure | Requires Hardware Testing | `COBD::detectProtocol` walks candidates; test `detect_golf_like_iso9141_when_auto_search_skips_kline` |
| R6.9 | Confirm success through valid diagnostic responses | Requires Hardware Testing | Success only on a validated `41 0D`/`41 00` reply; test `validate_positive_response` |
| R6.10 | Identify the detected protocol | Requires Hardware Testing | `COBD::getProtocol()` (ATDPN + ATDP); tests `get_protocol_reports_number_and_description`, `detect_auto_search_resolves_protocol_number` |
| R6.11 | Report the detected protocol to the app over BLE | Tested | Firmware `DET?`, `STAT?` DET/PROTO, `PROTO?` SEL/CACHED/BUS/BITS (engine test `det_status_reply`); app `DetectionStatus.parse` + `BleObdService.refreshDetectionStatus`; tests `protocol_detection_test.dart` (DET? group), `vehicle_connection_tools_test.dart` |
| R6.12 | Discover supported diagnostic capabilities | Requires Hardware Testing | Existing PID-map load in `COBD::init` (0100…01E0) kept; `DET?` reports `PID00` bitmap; engine test `det_status_reply` (PID00=BE1FB810) |
| R6.13 | Save the successful protocol for future connections | Requires Hardware Testing | `detConnected()` → `nvs_set_u8("OBD_PLAST")` (never experimental protocols); engine tests `boot_round_on_can_vehicle_…`, `invalid_stored_values_are_ignored` |
| R6.14 | Use protocol-specific init procedures | Requires Hardware Testing | Co-processor performs the bus init selected by ATSP; per-protocol probe timing in `OBD_PROTOCOL_TABLE` |
| R6.15 | Support legacy and modern vehicles | Requires Hardware Testing | Same engine covers CAN (fast path, cached) and K-Line (long timeouts); engine tests for both |
| R6.16 | No excessively short init timeouts | Requires Hardware Testing | 5-baud probe 6 s (was 1 s); test `legacy_init_fails_on_5baud_kline_without_progress_text` vs `new_init_connects_5baud_kline_without_progress_text` |
| R6.17 | Do not fail after a single attempt | Requires Hardware Testing | 2 attempts per protocol, then other candidates and the K-Line compatibility pass; test `detect_kline_compat_pass_for_nonstandard_keywords` |
| R6.18 | Prevent infinite detection loops | Tested | Rounds are bounded (finite candidate list, one compat pass); scheduler waits 5 s between rounds and backs off full rounds 60→120→240→300 s; engine test `schedule_short_rounds_and_full_round_backoff` |
| R6.19 | Prevent excessive ECU requests | Tested | Only 0100 per attempt, short rounds = 1 attempt, full rounds rate-limited (was `obd.init()` every loop cycle in 5.1.0); engine test `schedule_short_rounds_and_full_round_backoff` |
| R6.20 | Avoid unnecessary init attempts | Tested | Cached protocol first; short rounds between full rounds; manual selection tries only that protocol; engine tests `manual_selection_rounds_try_only_that_protocol`, `next_boot_uses_remembered_protocol_first` |
| R6.21 | Handle delayed ECU responses | Requires Hardware Testing | Long K-Line timeouts + `readPID` flushes late replies; tests `stale_reply_is_flushed_before_next_init`, `readpid_ignores_late_reply_of_previous_request` |
| R6.22 | Handle partial and invalid responses | Requires Hardware Testing | INVALID / DATA_ERROR results; test `invalid_and_checksum_replies` |
| R6.23 | Handle ignition changes where detectable | Requires Hardware Testing | Battery voltage rise to ≥13.2 V (+0.8 V) starts a round at once (`detDue`); ECU loss → `detRecoverSession` → ECU OFF/standby (unchanged path); engine tests `engine_start_triggers_round_at_once`, `recovery_fails_when_ignition_off` |
| R6.24 | Reset communication state cleanly between attempts | Requires Hardware Testing | `flushInput()` before ATZ/ATE0/ATH0/ATSP/probe; test `stale_reply_is_flushed_before_next_init` |
| R6.25 | Allow recovery time between attempts | Requires Hardware Testing | `retryDelay` within a protocol and `recoveryMs` between protocols; test `detect_ignition_off_is_bounded_and_reports_reason` |
| R6.26 | Prevent false-positive detection | Requires Hardware Testing | Reply must carry the requested PID echo and data bytes; `SEARCHING...`/`BUS INIT` text discarded; test `bus_init_error_recognised_after_progress_text` |
| R6.27 | Validate real ECU communication before reporting success | Requires Hardware Testing | As R6.9 |
| R6.28 | A Bluetooth connection is never treated as proof of ECU communication | Tested | `deriveConnectionPhase` (lib/models/protocol_detection.dart) reports `ecuConnected` only after DET? ECU=1 or a validated OBD/OBDH/UDS reply; `_observeVehicleLink` no longer counts other replies; tests `Bluetooth alone is never a vehicle connection`, `Bluetooth connected is not vehicle connected` |

## §7 Manual selection and connection tools

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| R7.1 | Check for existing equivalent functionality and improve it rather than duplicate | Implemented | Extended existing pieces instead of adding parallel ones: `PROTO?` reply (new fields), `FirmwareInfo.parseFields`, `DeviceRuntimeStatus`, the device management screen and the shared DiagCard/DiagNotice/DiagTag widgets; `diagnostic_scan_service` CAN detection fixed in place via `sessionBusFromProtoFields` |
| R7.2 | Selectable: Automatic detection | Tested | Dropdown entry `كشف تلقائي (مستحسن)` → `PROTO=AUTO` (`AppController.selectVehicleProtocol(null)`); firmware `detSelect`; tests `manual selection accepts only protocols the device lists`, engine `manual_selection_validation_and_persistence` |
| R7.3 | Selectable: J1850 PWM/VPW, only if supported | Tested | Not selectable by design: the ONE+ Model B has no J1850 transceiver. Firmware lists J1850 under `NOTSUP`; app rejects id 1/2 and shows why; tests `lists supported protocols…` (J1850 never selectable), `manual selection accepts only protocols the device lists` |
| R7.4 | Selectable: ISO 9141-2 | Requires Hardware Testing | Selectable as `PROTO=3` (ISO9141); app + firmware path tested (`manual selection accepts…`, engine `manual_selection_rounds_try_only_that_protocol`); co-processor behaviour on a real K-Line ECU unverified |
| R7.5 | Selectable: KWP2000 5-baud | Requires Hardware Testing | Selectable as `PROTO=4` (KWP_5BAUD); same software evidence as R7.4 |
| R7.6 | Selectable: KWP2000 fast | Requires Hardware Testing | Selectable as `PROTO=5` (KWP_FAST); same software evidence as R7.4 |
| R7.7 | Selectable: the four CAN variants | Requires Hardware Testing | Selectable as `PROTO=6/7/9/8` (CAN 11/500, 29/500, 11/250, 29/250); same software evidence as R7.4 |
| R7.8 | Selectable: supported manufacturer-specific protocols | Requires Hardware Testing | Only VAG KW1281 (`PROTO=10`) is offered, flagged experimental (`MX`): manual only, never cached, confirmation dialog in the app; whether the co-processor implements ATSP 10 is undocumented (see PROTOCOL_COMPATIBILITY_MATRIX.md) |
| R7.9 | Only protocols supported by the hardware and firmware are selectable | Implemented | Firmware accepts only `OBD_PF_MANUAL` protocols (`detSelect`); `PROTOS?` lists them and NOTSUP=J1850; engine tests `manual_selection_validation_and_persistence`, `protos_reply_lists_only_supported_protocols` |
| R7.10 | Tool: Retry vehicle connection | Tested | Button `إعادة محاولة الاتصال` → `AppController.retryVehicleConnection` → `DETECT`; tests `retry, full detection, reset and clear map to device commands`, engine `reset_and_detect_commands` |
| R7.11 | Tool: Restart protocol detection | Tested | Button `إعادة الكشف الكامل` → `DETECT FULL`; widget test `no ECU response: reason, advice and tools…` taps it; controller test as R7.10 |
| R7.12 | Tool: Reset diagnostic communication session | Tested | Button `إعادة ضبط جلسة التشخيص` → `OBDRESET`; device errors (ERR:STANDBY) shown; controller test as R7.10 |
| R7.13 | Tool: Clear cached protocol selection | Tested | Button `مسح البروتوكول المحفوظ` (confirmation dialog) → `PROTOCLR` + clears the app's per-vehicle protocol; widget test taps it through the dialog; controller test as R7.10 |
| R7.14 | Tool: Display current detected protocol | Tested | `_DetectedProtocol` in lib/screens/vehicle_connection_card.dart (name, bus, CAN bits, search method, PID count, ATDP text); widget test `connected over K-Line shows the detected protocol` |
| R7.15 | Tool: Display supported protocols | Tested | Expandable `_ProtocolList` from PROTOS? (bus, baud, init, auto/manual/experimental) + NOTSUP note; widget test opens `البروتوكولات المدعومة (8)` |
| R7.16 | Tool: Display firmware version | Tested | Existing firmware card in device_management_screen.dart (`displayVersion`, raw VER?/CAP?) kept; the connection card names the firmware when it is too old; widget test `firmware 5.1.0 asks for the update…` |
| R7.17 | Tool: Display ECU communication status | Tested | Phase tag + 4-step indicator (Bluetooth → interface → protocol → ECU) from `AppController.connectionPhase`; widget and controller tests |
| R7.18 | Tool: Display detection progress | Tested | `_DetectionProgress`: step n of m, protocol and init being tried, elapsed time, previous attempt result; 2 s polling while visible; widget test `detection in progress shows the protocol being tried` |
| R7.19 | Tool: Display detailed connection errors | Tested | DiagNotice with the device-reported reason (`InitResultKind.label`) and advice; widget test checks the TIMEOUT reason and ignition advice |
| R7.20 | Tool: Export diagnostic connection logs | Tested | Export sheet: selectable text, copy, PDF via `Printing.sharePdf`; content from `buildDetectionLogReport` (all DETLOG? pages); controller test `exported log has no VIN and a masked device id`. The share sheet itself needs a phone check |
| R7.21 | Professional UI for these tools | Tested | Card renders at 360 px width without overflow in 4 widget tests (`vehicle_connection_card_test.dart`); busy-state disables buttons; confirmation dialogs for destructive/experimental actions |
| R7.22 | Keep the existing design language and reuse its components | Implemented | Built only from existing components (DiagCard, DiagInfoRow, DiagTag, DiagNotice, Palette, AppColors), Arabic RTL, placed in the existing device management screen |

## §8 Legacy vehicle communication

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| R8.1 | K-Line initialization | Requires Hardware Testing | ESP32 side of K-Line init fixed (timeouts, flush, recovery, no ATZ storm); bit-level init done by the co-processor; FIRMWARE_MODIFICATIONS.md §38; library tests |
| R8.2 | K-Line wake-up | Requires Hardware Testing | Wake-up = 5-baud/fast init pattern sent by the co-processor; ESP32 now waits W5/P3 idle (1.5–2.5 s) before re-init and no longer interrupts a running init; `detect_ignition_off_is_bounded_and_reports_reason` (waits counted) |
| R8.3 | 5-baud initialization | Requires Hardware Testing | 6 s probe, 2.5 s retry/recovery; `new_init_connects_5baud_kline_without_progress_text` |
| R8.4 | Fast initialization | Requires Hardware Testing | 3 s probe, 1 s retry, 1.5 s recovery; `options_for_passes`, `protocol_table_is_consistent` |
| R8.5 | Protocol-specific baud rates | Requires Hardware Testing | Per-protocol bit rate selected via ATSP (CAN 500k/250k; K-Line 10.4 kbaud fixed in the co-processor); reported by PROTOS?; table in BLUETOOTH_PROTOCOL_SPECIFICATION.md §8.7 |
| R8.6 | ECU initialization timing | Requires Hardware Testing | 5-baud protocols allow 6 s for the first answer (W1–W4 + 2 s address byte ≈ 2.3–3.0 s); `utility/obd_detect.h` |
| R8.7 | Inter-byte timing | Blocked | Inter-byte timing (P1/P4) is generated inside the closed co-processor; the AT interface exposes no setting. Impact: cannot be tuned from the ESP32. Solution: co-processor firmware change (Freematics) or own K-Line hardware; documented PROTOCOL_DETECTION_ANALYSIS.md §6, FIRMWARE_MODIFICATIONS.md §46 |
| R8.8 | Inter-message timing | Requires Hardware Testing | Inter-message timing controlled where possible: request pacing (retry delay, recovery), P3/W5 idle before re-init, `ATST FF` (max P2) in the compatibility pass; `extra_commands_accepted_and_rejected_bits` |
| R8.9 | ECU response timeouts | Requires Hardware Testing | As R6.5 |
| R8.10 | Session keep-alive | Requires Hardware Testing | Keep-alive is sent by the co-processor (closed, unchanged); telelogger keeps polling PIDs every 1–5 s while connected; a lost session is recovered (same protocol, then automatic search: `recovery_same_protocol_then_automatic_search`) |
| R8.11 | Checksum validation | Requires Hardware Testing | Co-processor checksum failures surface as `<DATA ERROR`/`RX ERROR` and are classified `DATA_ERROR`; test `invalid_and_checksum_replies` |
| R8.12 | Diagnostic message headers | Tested | Headers are built by the co-processor (functional 0x33 / 7DF, correct for OBD-II, unchanged); detection runs with ATH0; ELM/Freematics numbering mismatch fixed by deriving CAN bit width from ATDP (`can_bits_from_description`, `protocol_from_description_is_numbering_independent`) |
| R8.13 | ECU addressing | Blocked | Generic functional addressing (0x33 / 7DF) correct and unchanged; physical addressing of VW modules (0x01) blocked: init-address setting (`ATIIA`) undocumented for the co-processor. Solution: confirm with Freematics or external K-Line hardware; no address scanning by design; matrix §3 |
| R8.14 | Diagnostic session recovery | Requires Hardware Testing | `detRecoverSession()`: same protocol (RECOVER pass) then automatic search with `ATSP 0`; engine tests `recovery_same_protocol_then_automatic_search`, `recovery_with_manual_selection_keeps_it` |
| R8.15 | Manufacturer-specific communication needs | Requires Hardware Testing | KW1281 experimental manual option only (matrix §3); other VW needs blocked as R8.13 |
| R8.16 | Legacy init must not harm CAN vehicles | Requires Hardware Testing | CAN vehicles: boot round = cached CAN protocol (1.5 s probe) or automatic search; K-Line timing applies only to K-Line candidates; library test `legacy_init_unchanged_for_can_vehicle`, engine test `boot_round_on_can_vehicle_…` |
| R8.17 | Use documented, supported init procedures | Implemented | Only documented ELM-style AT commands of the co-processor and ISO 9141-2/14230/15765 init performed by it; KW1281 path follows Freematics' own sample (`simple_obd_test.ino`); no custom bit-banging |
| R8.18 | No aggressive ECU scanning or arbitrary commands | Implemented | Detection sends only adapter AT commands and 0100 (010D for KW1281); no address scanning (see `detRun` header comment) |
| R8.19 | Read-only by default | Tested | Detection sends only AT commands and 0100/010D (library accepts only `AT…` extra commands); app test `retry, full detection, reset and clear map to device commands` asserts no UDS/DTCCLR is sent by the tools |

## §9 Firmware analysis and modification

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| R9.1 | Identify the real build target and all relevant libraries | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §2: target `firmware_v5/telelogger` (board esp-wrover-kit, espressif32@5.2.0), libraries FreematicsPlus (`FreematicsOBD`, `FreematicsPlus` CLink_UART, `utility/OBD.h`) |
| R9.2 | Analyse the 15 listed firmware areas | Implemented | `PROTOCOL_DETECTION_ANALYSIS.md` §3, §7 |
| R9.3 | Improve the existing detection function, not a competing one | Tested | `COBD::init` extended (options) + `COBD::detectProtocol`; telelogger calls them from `initialize()`/`process()` instead of `obd.init()`; no parallel init path. Firmware build SUCCESS (espressif32@5.2.0) |
| R9.4 | Improved automatic protocol detection | Requires Hardware Testing | `detRun`/`detDue` in telelogger.ino; 20 engine tests |
| R9.5 | Improved legacy vehicle compatibility | Requires Hardware Testing | K-Line timing, order, compat pass, caching (FIRMWARE_MODIFICATIONS.md §38); simulation tests |
| R9.6 | Improved K-Line initialization | Requires Hardware Testing | As R8.1–R8.4 |
| R9.7 | Improved ISO 9141-2 support | Requires Hardware Testing | As R5.3 |
| R9.8 | Improved ISO 14230-4 support | Requires Hardware Testing | As R5.4–R5.5 |
| R9.9 | Improved KWP2000 communication | Requires Hardware Testing | KWP2000 session traffic handled by the co-processor; ESP32 side: stale-reply flush in `readPID`, recovery; `readpid_ignores_late_reply_of_previous_request` |
| R9.10 | Improved CAN detection | Requires Hardware Testing | Explicit CAN attempts, definitive answers not retried, bit width from ATDP (FIRMWARE_MODIFICATIONS.md §39) |
| R9.11 | Improved ECU response validation | Requires Hardware Testing | `obdClassifyReply`, `obdReplyHasPid` in `utility/obd_detect.h`; `COBD::probePID`; tests `classify_known_error_texts`, `validate_positive_response`, `invalid_and_checksum_replies` pass |
| R9.12 | Protocol-specific timeout management | Requires Hardware Testing | `OBD_PROTOCOL_INFO` table in `utility/obd_detect.h` (CAN 1.5 s, KWP fast 3 s, 5-baud 6 s); test `new_init_connects_5baud_kline_without_progress_text` passes |
| R9.13 | Adaptive retry | Requires Hardware Testing | `retryMask`, `retryDelay`, per-protocol attempts in `COBD::init`; test `ignition_off_reasons`, `detect_manual_wrong_protocol_fails_cleanly` pass |
| R9.14 | Improved session recovery | Requires Hardware Testing | As R8.14 |
| R9.15 | Improved protocol status reporting | Tested | `DET?`, `PROTO?` (SEL/CACHED/BUS/BITS), `STAT?` (DET/PROTO); engine test `det_status_reply` |
| R9.16 | Manual protocol selection support | Tested | `PROTO=`/`PROTOCLR`, NVS `OBD_PSEL`; engine tests `manual_selection_*`, `selection_change_aborts_running_round_and_restarts` |
| R9.17 | Improved BLE diagnostic commands | Tested | New commands DET?, PROTOS?, DETLOG?, DETECT, OBDRESET, PROTO=, PROTOCLR, PHINT=; existing commands unchanged; engine tests |
| R9.18 | Detailed diagnostic error reporting | Tested | 13 `OBD_INIT_RESULT` reasons in DET? (LAST/ARES) and DETLOG? (RES); engine test `co_processor_not_answering` |
| R9.19 | Device capability reporting | Tested | `CAP?` CMDS lists the new commands; `PROTOS?` lists protocols with bus/baud/init/flags; engine test `protos_reply_lists_only_supported_protocols` |
| R9.20 | Firmware version reporting | Implemented | FIRMWARE_VERSION 5.2.0 (VER?); BLEP stays 2 (additive change) |
| R9.21 | Manufacturer-specific diagnostic support | Requires Hardware Testing | KW1281 experimental option; VW KWP2000 blocked (R5.15) |
| R9.22 | Keep existing commands and functions | Tested | All 5.1.0 commands kept in `bleHandleCommand`; firmware compiles; only additive reply fields |

## §10 App ↔ firmware communication

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| R10.1 | Review the existing BLE protocol | Implemented | Existing BLE protocol v2 reviewed in PROTOCOL_DETECTION_ANALYSIS.md §2 and §8 (STAT?/PROTO?/OBD/OBDH/UDS, whitelist, tags, 20-byte limit); only additive changes made |
| R10.2 | App shows device connection status | Tested | Phase `bluetoothDisconnected`/`bluetoothConnected` + existing device screen status; test `all phases` |
| R10.3 | App shows vehicle connection status | Tested | `connectionPhase.label` replaces the old vehicle label in vehicle_overview.dart and diagnostic_scanner_screen.dart; tests `all phases`, `Bluetooth connected is not vehicle connected` |
| R10.4 | App shows ECU communication status | Tested | Phase `ecuConnected` only after validated ECU replies; widget test `connected over K-Line…` |
| R10.5 | App shows automatic detection status | Tested | DET? state/mode shown (`detectionModeLabel`), automatic vs manual selection row; tests DET? group + widget tests |
| R10.6 | App shows the protocol currently being tested | Tested | DET? `TRY`/`PASS` → `_DetectionProgress`; widget test `detection in progress…` shows KWP 5-baud being tried |
| R10.7 | App shows the detected protocol | Tested | As R7.14 |
| R10.8 | App shows supported protocols | Tested | As R7.15 |
| R10.9 | App shows the init result | Tested | `آخر جولة كشف` row (result + duration) and previous attempt result; DET? `LAST`/`LASTMS`/`ARES` |
| R10.10 | App shows the init failure reason | Tested | As R7.19 |
| R10.11 | App shows retry status | Tested | Rows `جولات فاشلة متتالية` and `المحاولة التلقائية التالية` (DET? FAILS/NEXT, back-off explained); widget test checks `بعد 60 ث` |
| R10.12 | App shows ECU response information | Tested | Supported PID count from `PID00`, ATDP description, reply excerpts in the exported log; widget test checks `17 PID مدعوم (01-20)` |
| R10.13 | App shows firmware version | Tested | As R7.16 |
| R10.14 | App shows device capabilities | Tested | Existing CAP? table in device_management_screen.dart kept; `FirmwareInfo.supportsDetection`; test `CAP? advertises detection support` |
| R10.15 | New commands without duplicating existing ones | Tested | New command names only; app whitelist extended (`isCommandSupported`); test `new commands are whitelisted and fit the 20-byte limit`; existing tests (464 total) pass |
| R10.16 | Document each command: name, request, response, parameters, errors, timeouts, retry, compatibility | Implemented | BLUETOOTH_PROTOCOL_SPECIFICATION.md §8.7: each of the 8 commands with request, response, parameters, errors, app timeout/retry and compatibility; §6 new error codes; §9 timeouts; §10 compatibility |
| R10.17 | Distinguish: BLE connected / interface available / detecting / protocol detected / ECU established / unsupported protocol / no ECU response / init failure / interrupted | Tested | `VehicleConnectionPhase` (10 phases: BLE disconnected, BLE connected, interface available, detecting, protocol detected, ECU connected, unsupported protocol, no ECU response, init failed, interrupted); test `all phases` |
| R10.18 | Never show the vehicle as connected just because BLE is | Tested | As R6.28 |

## §11 Diagnostic logging

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| R11.1 | Log: date and time | Tested | Report `generated:` time and per-entry wall-clock time from DETLOG? `NOW`; test `DETLOG? is read page by page` (12 s gap reproduced) |
| R11.2 | Log: firmware version | Tested | Report `firmware:` line; test `exported log has no VIN…` |
| R11.3 | Log: device information | Tested | Report device type (CAP? DEV), masked device id, MTU; tests `contains the logged fields…`, `exported log…` |
| R11.4 | Log: Bluetooth connection status | Tested | Report `bluetooth:` state + MTU and `connection phase`; test `contains the logged fields…` |
| R11.5 | Log: detection start time | Tested | DETLOG? `T` converted to wall-clock time in the app; test `DETLOG? is read page by page` |
| R11.6 | Log: protocols attempted | Tested | DETLOG? `P` per attempt; engine test `detlog_pages_cover_the_whole_ring_buffer` |
| R11.7 | Log: init method | Tested | DETLOG? `PS` (pass) + PROTOS? init method per protocol |
| R11.8 | Log: baud rate | Tested | PROTOS? baud per protocol (joined in the app export) |
| R11.9 | Log: init result | Tested | DETLOG? `RES` per attempt |
| R11.10 | Log: ECU response status | Tested | DETLOG? `RES` + `RX` (reply excerpt) |
| R11.11 | Log: request and response data where available | Tested | DETLOG? `Q` (request 0100/010D) and `RX` (response excerpt, 31 chars) |
| R11.12 | Log: response time | Tested | DETLOG? `RT` (first answer) and `D` (attempt duration) |
| R11.13 | Log: timeout events | Tested | RES=TIMEOUT entries |
| R11.14 | Log: retry attempts | Tested | DETLOG? `PR` (probes per attempt) and repeated attempts per round |
| R11.15 | Log: invalid responses | Tested | RES=INVALID entries; library test `invalid_and_checksum_replies` |
| R11.16 | Log: checksum errors | Tested | RES=DATA_ERROR entries (co-processor checksum/RX errors) |
| R11.17 | Log: communication errors | Tested | RES=BUS_ERROR / BUS_INIT / NO_ADAPTER / STOPPED entries |
| R11.18 | Log: detected protocol | Tested | Round-end entry `K=E,P=<protocol>` |
| R11.19 | Log: final connection result | Tested | Round-end entry `RES` |
| R11.20 | Log: total detection duration | Tested | Round-end entry `D` (round duration); DET? `LASTMS` |
| R11.21 | Export or share the logs from the app | Tested | As R7.20 |
| R11.22 | No credentials or unnecessary personal data in exported logs | Tested | Report omits VIN, GPS, network settings; device id masked (`maskDeviceId`); tests `contains the logged fields and no personal data`, `exported log has no VIN and a masked device id` |

## §12 Protocol compatibility matrix

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| R12.1 | `PROTOCOL_COMPATIBILITY_MATRIX.md` with all 14 fields per protocol | Implemented | PROTOCOL_COMPATIBILITY_MATRIX.md §1–§5: all 14 fields for every protocol (16 rows incl. AUTO, J1939, raw CAN) |
| R12.2 | Use the required support classifications | Implemented | Uses the 8 required classifications verbatim (classification table + per-section verdicts) |
| R12.3 | Separate implemented support from verified vehicle compatibility | Implemented | Separate 'Implemented' vs 'Hardware-verified' columns; Physical Hardware and Real Vehicle Test Status rows 'Not performed' |

## §13 Testing and validation

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| R13.1 | Test procedure: Golf Mk4 2002 | Requires Hardware Testing | Procedure TEST_REPORT.md §13 R1 (9 steps + acceptance); simulation `golf_like_kline_car_found_by_first_full_round` |
| R13.2 | Test procedure: ISO 9141-2 vehicles | Requires Hardware Testing | Procedure §13 R5; simulation tests for ISO 9141-2 |
| R13.3 | Test procedure: K-Line vehicles | Requires Hardware Testing | Procedure §13 R5–R7 |
| R13.4 | Test procedure: KWP2000 vehicles | Requires Hardware Testing | Procedure §13 R6–R7 |
| R13.5 | Test procedure: 5-baud init vehicles | Requires Hardware Testing | Procedure §13 R5–R6 |
| R13.6 | Test procedure: fast init vehicles | Requires Hardware Testing | Procedure §13 R7 |
| R13.7 | Test procedure: CAN 11/500 | Requires Hardware Testing | Procedure §13 R2 (also the regression vehicle) |
| R13.8 | Test procedure: CAN 29/500 | Requires Hardware Testing | Procedure §13 R3 |
| R13.9 | Test procedure: CAN 11/250 | Requires Hardware Testing | Procedure §13 R4 |
| R13.10 | Test procedure: CAN 29/250 | Requires Hardware Testing | Procedure §13 R4 |
| R13.11 | Test procedure: other supported protocols | Requires Hardware Testing | KW1281 step 7 of §13 R1; co-processor command support §12 H3 |
| R13.12 | Verify automatic detection | Requires Hardware Testing | Simulation: TEST_REPORT.md §10 (automatic rounds, cached, full); procedures §13 |
| R13.13 | Verify manual selection | Requires Hardware Testing | Simulation: `manual_selection_*` engine tests, app selection tests; procedure §13 R8 |
| R13.14 | Verify wrong-protocol selection handling | Requires Hardware Testing | Simulation: `detect_manual_wrong_protocol_fails_cleanly`; procedure §13 R8 |
| R13.15 | Verify no-ECU-response handling | Requires Hardware Testing | Simulation: `detect_ignition_off_is_bounded_and_reports_reason`; app phase `noEcuResponse` widget test |
| R13.16 | Verify init timeout handling | Requires Hardware Testing | Simulation: TIMEOUT results and bounded rounds (`schedule_short_rounds_and_full_round_backoff`) |
| R13.17 | Verify delayed response handling | Requires Hardware Testing | Simulation: `stale_reply_is_flushed_before_next_init`, `readpid_ignores_late_reply_of_previous_request`, 5-baud 2.6 s answer |
| R13.18 | Verify invalid response handling | Requires Hardware Testing | Simulation: `invalid_and_checksum_replies`, `bus_init_error_recognised_after_progress_text` |
| R13.19 | Verify automatic retry | Requires Hardware Testing | Simulation: `schedule_short_rounds_and_full_round_backoff`, retry masks |
| R13.20 | Verify recovery after a failed init | Requires Hardware Testing | Simulation: `recovery_same_protocol_then_automatic_search`, `recovery_with_manual_selection_keeps_it` |
| R13.21 | Verify BLE disconnect and reconnect | Requires Hardware Testing | Firmware detection does not depend on BLE; app clears and reloads detection state on reconnect (handshake loads PROTOS?/DET?); procedure §13 R10 |
| R13.22 | Verify ignition off | Requires Hardware Testing | Simulation: `recovery_fails_when_ignition_off` (ECU OFF in 9.8 s); procedure §13 R9 |
| R13.23 | Verify ignition restart | Requires Hardware Testing | Simulation: `engine_start_triggers_round_at_once`; procedure §13 R9 |
| R13.24 | Verify device restart | Requires Hardware Testing | Simulation: `next_boot_uses_remembered_protocol_first`, `invalid_stored_values_are_ignored` (NVS); procedure §12 H5 |
| R13.25 | Verify repeated connection attempts | Requires Hardware Testing | Simulation: back-off and short rounds; `reset_and_detect_commands` (OK:RUNNING, OK:CONNECTED) |
| R13.26 | Verify connection stability | Requires Hardware Testing | Procedure §13 R11 (30 min drive) |
| R13.27 | Verify diagnostic session stability | Requires Hardware Testing | Procedure §13 R11; no detection rounds while connected (`detDue` only when not OBD_READY) |
| R13.28 | Regression: BLE communication | Requires Hardware Testing | Software: BLE protocol tests pass unchanged (`ble_protocol_v2_test`, `ble_command_whitelist_test`); radio behaviour §12 H2 |
| R13.29 | Regression: DTC reading | Requires Hardware Testing | Software: existing DTC tests pass unmodified (`diagnostic_scan_service_test`, `app_controller_v2_test`); vehicle §13 R2 |
| R13.30 | Regression: freeze frame | Requires Hardware Testing | Software: freeze-frame tests pass unmodified; vehicle §13 R2 |
| R13.31 | Regression: live data | Requires Hardware Testing | Software: `live_data_screen_test` passes unmodified; vehicle §13 R2 |
| R13.32 | Regression: VIN | Requires Hardware Testing | Software: `vin_registration_test` passes unmodified; vehicle §13 R2 |
| R13.33 | Regression: vehicle information | Requires Hardware Testing | Software: scan/vehicle info tests pass unmodified; vehicle §13 R2 |
| R13.34 | Regression: diagnostic functions | Requires Hardware Testing | Software: comprehensive scan tests pass; `diagnostic_scan_service` CAN derivation now uses the shared helper; vehicle §13 R2 |
| R13.35 | Regression: app features | Tested | flutter test: 464 passed (431 pre-existing unmodified + 33 new); flutter analyze: no issues |
| R13.36 | Regression: firmware commands | Requires Hardware Testing | All 5.1.0 commands dispatched unchanged (diff review), firmware compiles; on-device check §12 H1–H2 |
| R13.37 | Compile the firmware with the correct board and dependencies | Tested | `pio run` with espressif32@5.2.0, board esp-wrover-kit, huge_app: SUCCESS, RAM 53,720 B (16.4 %), Flash 1,524,429 B (48.5 %) |
| R13.38 | List the tests that still need real-world validation | Implemented | TEST_REPORT.md §12 (hardware H1–H6), §13 (vehicles R1–R11), §14 |
| R13.39 | Do not claim the vehicle issue is fixed without a physical test | Implemented | Stated in PROTOCOL_COMPATIBILITY_MATRIX.md §6, TEST_REPORT.md §13–§14, PROTOCOL_DETECTION_ANALYSIS.md §11, FIRMWARE_MODIFICATIONS.md Part 2 header, CHANGELOG.md |

## §14 Mandatory documentation

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| R14.1 | `PROTOCOL_DETECTION_ANALYSIS.md` (11 required parts) | Implemented | PROTOCOL_DETECTION_ANALYSIS.md: issue §1, existing mechanism §3, root cause §4/§4.1, Golf §5, hardware §6, firmware §7, app §8, proposed §9, implemented §10.1–§10.3, evidence §10.4, remaining §11 |
| R14.2 | `FIRMWARE_MODIFICATIONS.md` (21 required parts, before/after code) | Implemented | FIRMWARE_MODIFICATIONS.md Part 2 §28–§47 cover all 21 parts (versions, paths, new files, functions, libraries, original/new behaviour and reason, detection/K-Line/CAN/VW/BLE/timeout changes, compatibility, build config, compile results, limitations, physical tests) + before/after code §36 |
| R14.3 | `BLUETOOTH_PROTOCOL_SPECIFICATION.md` updated | Implemented | BLUETOOTH_PROTOCOL_SPECIFICATION.md updated (header, §4, §5, §6, §8.1–§8.7, §9, §10) |
| R14.4 | `PROTOCOL_COMPATIBILITY_MATRIX.md` | Implemented | PROTOCOL_COMPATIBILITY_MATRIX.md (new; no equivalent existed, DEVICE_CAPABILITIES.md §2 now points to it) |
| R14.5 | `TEST_REPORT.md` (10 required parts) | Implemented | TEST_REPORT.md Part 2: executed/passed/failed §8, compilation §9, protocol detection §10, regression §11, physical hardware §12, real vehicles §13, unverified protocols and remaining issues §14 |
| R14.6 | `CHANGELOG.md` | Implemented | CHANGELOG.md entry 2026-12-02 (firmware, app, tooling, docs, compatibility) |
| R14.7 | Update existing docs, no duplicates | Implemented | Existing files updated in place (FIRMWARE_MODIFICATIONS, BLUETOOTH_PROTOCOL_SPECIFICATION, TEST_REPORT, CHANGELOG, DEVICE_CAPABILITIES); new files only where none existed (PROTOCOL_COMPATIBILITY_MATRIX, PROTOCOL_DETECTION_ANALYSIS, IMPLEMENTATION_PROGRESS) |

## §15 Build, installation and rollback

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| R15.1 | Development environment | Implemented | FIRMWARE_MODIFICATIONS.md §48 (PlatformIO 6.x, espressif32@5.2.0, Python, USB driver) |
| R15.2 | Required libraries | Implemented | §44, §34 (bundled FreematicsPlus, httpd; no external libraries) |
| R15.3 | Dependency versions | Implemented | §44, §19 (ESP-IDF 4.4.2, Arduino-ESP32 2.0.5, toolchain 8.4.0) |
| R15.4 | Target board configuration | Implemented | §44 (esp-wrover-kit, 160 MHz, qio→dio upload, huge_app) |
| R15.5 | Compilation settings | Implemented | §44 (config.h unchanged, pinned platform config) |
| R15.6 | Build commands | Tested | §48 commands; executed: pio build SUCCESS, `sh firmware_tests/run_tests.sh` 0 failures |
| R15.7 | Generated binaries | Tested | firmware_release/telelogger-5.2.0/ (bootloader, partitions, boot_app0, firmware.bin) with SHA256SUMS; offsets from the platform builder (§48) |
| R15.8 | Flashing procedure | Implemented | §50 esptool command (offsets 0x1000/0x8000/0xe000/0x10000, dio, 40 MHz) and pio upload; not executed (no approval, no device) |
| R15.9 | Installation verification | Implemented | §51 steps 1–2, 5 |
| R15.10 | Protocol detection verification | Implemented | §51 steps 3–4 (DET?/PROTO?/DETLOG? expectations) |
| R15.11 | Golf Mk4 connection test procedure | Implemented | TEST_REPORT.md §13 R1, referenced from §51 |
| R15.12 | Troubleshooting | Implemented | §52 troubleshooting table (8 symptoms) |
| R15.13 | Backup of the previous firmware | Implemented | §49 full 4 MB `read_flash` backup with size and hash check |
| R15.14 | Rollback procedure | Tested | §53: backup restore, 5.1.0 rollback image built from commit 3b60431 (build SUCCESS, SHA256SUMS), source rollback; vendor binary assessed |
| R15.15 | Do not flash without explicit approval | Implemented | No flash/write command was run in this work; every flashing step is marked 'only after your explicit approval' |

## §16 Final deliverables

| ID | Deliverable | Status | Evidence |
|---|---|---|---|
| D1 | Improved app source | Tested | lib/models/protocol_detection.dart (new), lib/screens/vehicle_connection_card.dart (new), lib/ble_obd_service.dart, lib/controllers/app_controller.dart, lib/services/diagnostic_scan_service.dart, lib/screens/device_management_screen.dart, diagnostic_scanner_screen.dart, home_widgets/vehicle_overview.dart; flutter analyze clean, flutter test 464 passed (33 new in test/protocol_detection_test.dart, vehicle_connection_tools_test.dart, vehicle_connection_card_test.dart) |
| D2 | Improved firmware_v5 source | Tested | telelogger.ino (5.2.0 engine + 8 BLE commands), FreematicsOBD.cpp/.h, FreematicsPlus.cpp/.h, FreematicsBase.h, utility/OBD.h, utility/obd_detect.h (new); host tests `sh firmware_tests/run_tests.sh` 0 failures; pio build SUCCESS |
| D3 | Compiled firmware binaries | Tested | firmware_release/telelogger-5.2.0/ (4 images + SHA256SUMS, firmware.bin 1,530,208 B) and firmware_release/telelogger-5.1.0-rollback/; built, not flashed |
| D4 | Summary of the detection issue | Implemented | PROTOCOL_DETECTION_ANALYSIS.md §1, §4–§5; FIRMWARE_MODIFICATIONS.md §28 |
| D5 | Explanation of the solution | Implemented | PROTOCOL_DETECTION_ANALYSIS.md §9–§10; FIRMWARE_MODIFICATIONS.md §35–§41 |
| D6 | Modified files and functions | Implemented | FIRMWARE_MODIFICATIONS.md §30–§33 (files, new files, functions); PROTOCOL_DETECTION_ANALYSIS.md §10.1–§10.3 (app files) |
| D7 | New or improved protocols | Implemented | Explicit per-protocol attempts for ISO 9141-2, KWP 5-baud/fast, 4 CAN variants, compatibility pass, experimental KW1281 manual option; PROTOCOL_COMPATIBILITY_MATRIX.md; CHANGELOG.md 5.2.0 |
| D8 | Compatibility matrix | Implemented | PROTOCOL_COMPATIBILITY_MATRIX.md |
| D9 | Firmware modification docs | Implemented | FIRMWARE_MODIFICATIONS.md Part 2 §28–§53 |
| D10 | Install and rollback instructions | Implemented | FIRMWARE_MODIFICATIONS.md §48 build, §49 backup, §50 flash, §51 verify, §52 troubleshooting, §53 rollback |
| D11 | Compile and test results | Tested | TEST_REPORT.md Part 2 §8–§11; FIRMWARE_MODIFICATIONS.md §45; results rerun at the final audit |
| D12 | Remaining limitations | Implemented | FIRMWARE_MODIFICATIONS.md §46; TEST_REPORT.md §14; PROTOCOL_COMPATIBILITY_MATRIX.md §3–§5; PROTOCOL_DETECTION_ANALYSIS.md §11 |
| D13 | Golf Mk4 2002 test procedure | Implemented | TEST_REPORT.md §13 R1 (9 steps, expected log lines, acceptance criteria); log interpretation PROTOCOL_DETECTION_ANALYSIS.md §10.5 |
| D14 | Further compatibility recommendations | Implemented | PROTOCOL_DETECTION_ANALYSIS.md §11; PROTOCOL_COMPATIBILITY_MATRIX.md §3–§4 (required hardware/firmware per blocked protocol) |

## §17 Acceptance criteria

| ID | Criterion | Status | Evidence |
|---|---|---|---|
| A1 | Better automatic detection | Requires Hardware Testing | Implemented: scheduled rounds, explicit per-protocol attempts, protocol-specific timeouts, cache, recovery, ignition trigger (R6/R9); simulated in firmware_tests/engine_tests.cpp; improvement on real vehicles not yet measured (TEST_REPORT.md §13) |
| A2 | All technically feasible protocols supported | Requires Hardware Testing | Every protocol the co-processor exposes is attempted (R5.3–R5.9); J1850 blocked by hardware (R5.1–R5.2); VW KWP2000 at 0x01 blocked (R5.15); none hardware-verified |
| A3 | Better legacy compatibility | Requires Hardware Testing | K-Line timing, order, 5-baud probe time, compat pass, P3/W5 waits (R8.1–R8.4, R9.5–R9.9); simulated Golf-like vehicle found in the first full round; real legacy vehicles untested |
| A4 | Golf Mk4 issue addressed where technically possible | Requires Hardware Testing | All causes within the ESP32/app reach fixed (PROTOCOL_DETECTION_ANALYSIS.md §4, §10); NOT confirmed on the Golf — procedure TEST_REPORT.md §13 R1 |
| A5 | BLE versus ECU connectivity distinguished | Tested | Separate BLE and vehicle states + 9 connection phases; tests `Bluetooth connected is not vehicle connected` and widget test 'no ECU response' |
| A6 | Manual protocol selection | Tested | PROTO=/PROTOCLR/PHINT= firmware (`manual_selection_validation_and_persistence`) and app selector tests (J1850 rejected, OK:VOLATILE, per-vehicle memory) |
| A7 | Meaningful error reporting | Tested | Per-attempt result names (TIMEOUT, NO DATA, BUS INIT ERROR, …), ERR:STANDBY/UNSUPPORTED/NVS, Arabic reason + advice in the card; tests in protocol_detection_test.dart and vehicle_connection_card_test.dart |
| A8 | Detailed detection logs | Tested | 24-entry DETLOG ring with protocol, pass, result, duration, voltage, commands accepted; DETLOG? paging and export tests (device id masked, no VIN) |
| A9 | Existing functionality preserved | Tested | No deletions (R2.2); 431 pre-existing Flutter tests pass unmodified; legacy `COBD::init()` host test; all 5.1.0 commands dispatched. On-device confirmation: TEST_REPORT.md §12 H1–H2 |
| A10 | No regressions on supported vehicles | Requires Hardware Testing | Simulation: CAN vehicle connects in the first attempt and caches the protocol; real-vehicle regression TEST_REPORT.md §13 R2–R4 |
| A11 | No duplicate implementations | Implemented | Diff review: existing functions extended, one shared CAN-bus helper replaces two copies, no duplicate parser/mapping/masking helper (R2.5) |
| A12 | App ↔ firmware compatibility kept | Tested | New app + 5.1.0 sends no new command; 5.2.0 fields additive; BLE protocol stays v2 (R2.10) |
| A13 | Significant changes documented | Implemented | D4–D14 documents; CHANGELOG.md 5.2.0 |
| A14 | Unsupported protocols and hardware limits identified | Implemented | PROTOCOL_COMPATIBILITY_MATRIX.md §3–§5; DEVICE_CAPABILITIES.md §2; PROTOS? NOTSUP list |
| A15 | Items needing physical validation identified | Implemented | TEST_REPORT.md §12–§14; this checklist marks 99+ items 'Requires Hardware Testing' |
| A16 | No vehicle compatibility claimed without evidence | Implemented | No protocol in the hardware-verified class; Golf stated as not physically tested in every document; KW1281 labelled experimental (R2.12) |

---

# Part 2 — AI Vehicle Assistant (`AI_VEHICLE_ASSISTANT_REQUIREMENTS.md`)

This part tracks every requirement in `AI_VEHICLE_ASSISTANT_REQUIREMENTS.md`. Requirement IDs start with `AI` (acceptance criteria `AIA`) so they never collide with Part 1.

**Status values (Part 2)**

| Status | Meaning |
|---|---|
| **Pending** | Not started. |
| **In Progress** | Being worked on. |
| **Implemented** | Code or document written; no automated test covers it. |
| **Tested** | Implemented and covered by an automated test that passes here (mocked Backend where a Backend is involved). |
| **Requires Backend Implementation** | The app side is done and tested against a simulated Backend; the feature needs the Backend endpoints in `AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md`. |
| **Requires Integration Testing** | The app side and the Backend contract are done; only an end-to-end test against the real Backend (or a real vehicle) can confirm it. |
| **Blocked** | Cannot be done here. The reason is given in Evidence. |

Mocked Backend responses in tests are simulated and labelled as such; they are not evidence that the real Backend works.

AI assistant last updated: final audit (spec reread section by section; all 247 requirements have a status and evidence; 526 tests pass, analyze clean; no real Backend integration verified)

## §2 Mandatory development rules

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI2.1 | Analyse the existing project (11 areas) before implementation | Implemented | AI_VEHICLE_ASSISTANT_IMPLEMENTATION.md §1 (vehicle management, diagnostics, DTC analysis, AI integration, history, maintenance, live data, baseline, Backend API, UI/navigation, architecture analysed before changes) and §2 plan |
| AI2.2 | Do not delete any file, function, service, component or feature without approval | Tested | No file or function removed: removed diff lines in assistant-touched files are only replacements (private _VehicleImageCard made public VehicleImageCard; AppController healthBackend initializer now injectable; ai_analysis result branch wrapped in a list). 464 pre-existing tests pass unmodified |
| AI2.3 | Do not remove or disable existing working functionality | Tested | All 464 pre-existing tests pass unmodified (flutter test 526 passed); hooks in existing screens are optional or shown only for the active registered vehicle |
| AI2.4 | No duplicate implementations | Implemented | One API client (HealthBackendApi extended), models as part of backend_analysis.dart reusing its parsers, navigation via openNotificationLink, VehicleImageCard reused instead of copied, sanitizeUserText shared by API and context builder |
| AI2.5 | Improve and extend existing features instead of duplicating them | Implemented | Extended HealthBackendApi, AppController (assistant, isScanConfirmedOnServer), AppScope.maybeOf, MaintenanceCenterScreen/NotificationsScreen optional callbacks, VehicleImageCard height |
| AI2.6 | Reuse existing API services | Tested | Assistant endpoints added to HealthBackendApi (same _send core, retries, idempotency, error kinds); test/ai_assistant_api_test.dart |
| AI2.7 | Reuse existing models and UI components | Implemented | Reused FindingSeverity, DtcState, HealthSensorKeys, LiveValue, DiagnosticScanSession, DtcRecord, MaintenanceRecord, BaselineComparison, TripSummary, VehicleNotification; UI DiagCard, DiagNotice, DiagTag, DiagInfoRow, EmptyState, ErrorBanner, DtcCodeBadge, SensorSparkline, MotionEntrance, VehicleImageCard (AI_VEHICLE_ASSISTANT_IMPLEMENTATION.md §5-§7) |
| AI2.8 | Reuse existing DTC analysis functionality | Implemented | DTC attachments use dtcAnalysis.faultForCode descriptions and DtcRecord history; DTC evidence opens FaultDetailsScreen; no second DTC service |
| AI2.9 | Reuse existing historical diagnostic analysis functionality | Implemented | Previous multi-session analyses (multiAnalysisHistory) attachable by analysisId; AI analysis result screen has an assistant entry; correlation stays in the Backend |
| AI2.10 | Reuse the existing Vehicle Health Baseline system | Implemented | BaselineController remote comparison, completeness and preliminary items feed baselineAttachment and local suggestions; baseline evidence/action opens BaselineScreen |
| AI2.11 | Preserve the existing application architecture | Implemented | Same pattern as MaintenanceCenterController/TripLogController: ChangeNotifier owned by AppController; AppScope; MaterialPageRoute navigation |
| AI2.12 | Preserve the visual identity and design language | Tested | Palette/AppColors, existing cards and notices; widget tests render at 360 px without overflow (test/vehicle_assistant_screen_test.dart) |
| AI2.13 | Never present fabricated or simulated information as genuine vehicle data | Tested | No simulated answers in the app; overview shows 'غير متاح'/'لم تُقرأ' instead of values (widget test 'overview without invented values'); mocks only in tests, labelled simulated |
| AI2.14 | Do not integrate Gemini directly into the application | Tested | No Gemini SDK/key in pubspec or lib; all AI via HealthBackendApi assistant endpoints (API tests) |
| AI2.15 | Do not build a new Backend | Implemented | No Backend code written; only the requirements document |
| AI2.16 | Do not design or modify the Backend database | Implemented | Backend document explicitly avoids database design (§1, §9, §20) |
| AI2.17 | No unnecessary architectural changes | Implemented | No new dependency; one new controller and part file; existing layers kept (AI_VEHICLE_ASSISTANT_IMPLEMENTATION.md §3) |
| AI2.18 | Do not modify the firmware unless technically necessary | Implemented | No firmware file changed for this feature |

## §1, §3 Assistant concept

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI3.1 | A dedicated assistant for every registered vehicle, keyed by Vehicle ID | Tested | assistant.setVehicle('vehicle:<serverId>') from AppController._onActiveVehicleChanged (select, register and restore all call it); paths health/vehicles/{v}/assistant; widget test 'AppController switches the assistant with the active vehicle'; controller and API tests |
| AI3.2 | Each vehicle has its own conversation history and diagnostic context | Requires Backend Implementation | App keeps per-vehicle state and requests vehicle-scoped lists (A2/A6); permanent per-vehicle history is stored by the Backend (A1-A6 not deployed) |
| AI3.3 | Information of one vehicle is never mixed with another | Tested | Vehicle switch clears all state and drops late events; responses/attachments of another vehicle rejected (controller 'switching vehicle mid-stream…', API CONTEXT_MISMATCH tests) |
| AI3.4 | All questions and answers are associated with the open vehicle | Tested | Every request carries vehicleId in path and body; widget conversation test checks the body |
| AI3.5 | Use actual vehicle information, plus general automotive knowledge when needed | Requires Backend Implementation | App sends references, local summaries and live data; Backend combines them with general knowledge (Backend doc §9-§12) |
| AI3.6 | Distinguish the 8 information kinds (vehicle-specific, general, confirmed, historical, AI interpretation, possible cause, unverified assumption, unavailable) | Tested | AssistantInfoKind with 8 kinds parsed and labelled (AssistantSectionView); widget test shows 'سبب محتمل — غير مؤكد' and 'معرفة عامة' |
| AI3.7 | Multi-turn conversations without repeating the problem | Requires Backend Implementation | Messages kept in one conversation and follow-up chips; context of earlier turns is built by the Backend (Backend doc §10) |

## §4 Vehicle data sources

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI4.1 | Basic vehicle information (ID, VIN, make, model, year, engine, fuel, transmission, odometer and source, protocols, ECUs, systems, PIDs, capabilities) | Implemented | Vehicle id/VIN/make/model/year from the registered vehicle; capabilities, protocols, PIDs retrieved by the Backend from existing records (Backend doc §9.1 #1-#2); engine/fuel/transmission only if the Backend has them |
| AI4.2 | DTCs: current, active, confirmed, stored, pending, permanent, historical, recurring, disappeared, cleared, returned after repair, severity, causes, previous analysis, ECUs, systems | Tested | dtcAttachment carries state, first/last seen, occurrences, returned after clear, cleared at, statesSeen, ECU, description ('DTC attachment carries the known history only'); severity/causes from the Backend |
| AI4.3 | Freeze frame data | Implemented | freezeFrameAttachment (frame, ECU, trigger DTC, values with units); attached from DTC details, faults screen and scanner |
| AI4.4 | Vehicle health history (sessions, dates, results, previous AI analysis, first/last detection, occurrences, progression, relationships, comparisons, scanned/unsupported/inaccessible systems) | Implemented | sessionAttachment (dates, mode, status, codes by state, MIL, readiness, unavailable features); history and session screens attach sessions; analyses attachable |
| AI4.5 | Maintenance history (records, last oil change, mileage, intervals, upcoming, overdue, replaced parts, repairs, notes, pre/post-repair results) | Implemented | maintenanceRecordAttachment (parts, odometer, codes before, verification, notes) and maintenanceItemAttachment (due state, remaining km/days) |
| AI4.6 | Live and historical sensor data | Tested | Live snapshot and session summary from existing live values; sensorHistoryAttachment statistics; recordings summaries (context builder tests) |
| AI4.7 | Vehicle Health Baseline (reference, current, deviations, gradual changes, conditions, completeness, confidence, pre/post maintenance, trends) | Implemented | baselineAttachment (remote deviations or local preliminary + completeness); deviations drive suggestions |
| AI4.8 | Additional information (health score, trips, notifications, reports, AI reports, mileage, fuel, battery, charging, readiness monitors) | Implemented | Health score, trips, notifications, current diagnostic report and previous AI analyses attachable (attach sheet); readiness via session summary |
| AI4.9 | Unavailable or unsupported information is never treated as a healthy condition | Tested | Overview shows not available / not read; snapshot omitted when nothing fresh; Backend rule §9.2(4) never treat missing data as healthy |

## §5 Supported question categories

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI5.1 | Questions in natural language without technical knowledge | Requires Backend Implementation | Free-text composer and suggestions in plain language; understanding is done by the Backend |
| AI5.2 | Diagnostic questions | Requires Backend Implementation | Diagnostic suggestions and DTC context provided by the app; answers by the Backend |
| AI5.3 | Maintenance questions | Requires Backend Implementation | Maintenance context and suggestions provided; answers by the Backend |
| AI5.4 | Live data questions | Requires Backend Implementation | Live snapshot attachment provided; answers by the Backend |
| AI5.5 | Vehicle health history questions | Requires Backend Implementation | Sessions/analyses/sensor history attachable; answers by the Backend |
| AI5.6 | Safety and repair priority questions | Requires Backend Implementation | Safety suggestions and disclaimer in UI; severity/priority from the Backend |
| AI5.7 | Evidence-based answers that state limitations and never guarantee safety | Implemented | UI shows sufficiency, limitations, recommended tests and a permanent safety disclaimer; Backend rules §12(3-4) |

## §6 Multi-turn conversations and management

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI6.1 | Follow-up questions keep the conversation context | Requires Backend Implementation | Follow-up chips and single conversation thread in the app; context management by the Backend (Backend doc §10) |
| AI6.2 | Create new conversations | Tested | createAssistantConversation on first message (controller + API tests); Backend A1 not deployed |
| AI6.3 | Associate conversations with a specific vehicle | Tested | Conversation has vehicleId; foreign conversations rejected (API tests) |
| AI6.4 | Retrieve previous conversations | Tested | loadConversations/loadMoreConversations against simulated A2 (controller tests); Requires Backend A2 for real data |
| AI6.5 | Continue existing conversations | Tested | openConversation loads A3 + A6 and sends into the same conversation (controller regenerate test) |
| AI6.6 | Display message timestamps | Implemented | Each bubble shows assistantTime(createdAt) |
| AI6.7 | Retry failed messages | Tested | retry(requestId) with the same id ('a failure before the server received it can be retried with the same id') |
| AI6.8 | Regenerate AI responses | Tested | regenerate replaces the latest answer; failure restores it (controller test) |
| AI6.9 | Copy responses | Implemented | Copy button writes the answer Markdown to the clipboard |
| AI6.10 | Share responses | Implemented | Share exports the answer through the existing PDF report service (shareAssistantAnswer); not exercised on a device |
| AI6.11 | Search conversations (when supported) | Tested | Server search with q; fallback to local filtering when rejected ('search falls back…') |
| AI6.12 | Rename conversations | Tested | renameConversation via A4 ('rename and delete update the list') |
| AI6.13 | Delete conversations after explicit confirmation | Tested | Delete only after an explicit dialog (deleteAssistantConversation); controller delete test |
| AI6.14 | Permanent conversation storage is a Backend responsibility | Requires Backend Implementation | App keeps no permanent copy; storage specified in Backend doc A1-A6 |
| AI6.15 | Never mix conversation context between vehicles | Tested | Per-vehicle epoch drops late events; state cleared on switch (controller isolation tests; widget test 'AppController switches the assistant with the active vehicle') |

## §7 Live vehicle context

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI7.1 | Attach current readings or a recorded set to a question while connected | Requires Integration Testing | Live snapshot (instant/session) attachments from the live screen and attach sheet; tested with injected live values; needs a real connected vehicle |
| AI7.2 | Collect live data through the existing OBD services | Tested | Snapshot built from AppController.liveValues (existing live service); 'a live snapshot never sends an OBD command' |
| AI7.3 | Timestamp of every reading | Tested | sampledAt per reading = live value timestamp (context builder test) |
| AI7.4 | Measurement source and unit | Tested | source obd/adapter, unit code + unitLabel (context builder test) |
| AI7.5 | Operating conditions when available | Tested | operatingCondition from the existing OperatingConditionClassifier (idle in test) |
| AI7.6 | Aggregate only the information relevant to the question | Implemented | Only selected attachments and core sensors are sent; Backend aggregates (Backend doc §10) |
| AI7.7 | Send the question and selected information to the Backend | Tested | liveData in the message request body (API test) |
| AI7.8 | Backend performs the analysis through Gemini | Requires Backend Implementation | Gemini analysis specified in Backend doc §11 |
| AI7.9 | Receive and display the structured response | Tested | Structured response rendered (widget conversation test) |
| AI7.10 | Reuse the existing Live Data service; no duplicate sensor collection | Tested | No new collector; reuses liveValues and liveRecordings |
| AI7.11 | Do not send every available sensor | Tested | Selected keys only, max 20 readings ('only selected sensors are sent, capped') |
| AI7.12 | Do not stream all vehicle data continuously to Gemini | Implemented | Snapshots sent only with the message they belong to; no background streaming code exists |
| AI7.13 | Individual sensor snapshots | Tested | Instant snapshot mode |
| AI7.14 | Summaries from a selected recording period | Tested | Session summary mode and recording summary attachment |
| AI7.15 | Minimum, maximum and average when available | Tested | min/max/avg/count in session mode and recordings |
| AI7.16 | Recording start and end timestamps | Tested | windowStart/windowEnd and recording startedAt/endedAt |
| AI7.17 | Distinguish live readings from historical readings | Tested | isLive true for snapshots; recordings and history marked historical; SensorCard live/historical tag |
| AI7.18 | Never present stale readings as current | Tested | Values older than 12 s excluded and listed in excludedStale ('nothing fresh → no snapshot') |
| AI7.19 | Do not interrupt existing diagnostic functions while collecting | Tested | No OBD/BLE command issued by the assistant (widget test) |
| AI7.20 | No interference between Bluetooth, live monitoring and diagnostic scans | Tested | Same as AI7.19; the assistant only reads cached values |
| AI7.21 | The assistant cannot send arbitrary commands to ECUs | Tested | No ECU command path exists; actions allowlisted (SEND_ECU_COMMAND rejected in widget test) |
| AI7.22 | No ECU modifications through the conversation interface | Tested | No write action in the allowlist; CLEAR_DTC rejected |
| AI7.23 | Without a vehicle connection the assistant works from history | Tested | Without a connection, liveData {available:false, reason} is sent and the conversation works (widget conversation test) |
| AI7.24 | Tell the user when live data is unavailable | Tested | 'البيانات الحية غير متاحة' notice with the reason (widget test) |

## §8 Intelligent historical analysis

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI8.1 | Correlation, root cause, history, maintenance correlation, trends, baseline comparison, repair verification, preventive maintenance, failure indicators, performance comparisons | Requires Backend Implementation | App submits history references; analysis types specified in Backend doc §9-§12 |
| AI8.2 | Potential relationships are never presented as confirmed causes | Tested | Possible causes rendered under 'سبب محتمل — غير مؤكد' (widget test); Backend rule §12(2) |
| AI8.3 | Backend performs the analysis; the app submits information and displays results | Requires Backend Implementation | App submits and displays; Backend analysis not deployed |

## §9 Evidence-based responses

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI9.1 | Identify the actual data that supports vehicle-specific answers (structured references) | Requires Backend Implementation | Source model and rendering tested; evidence generation is a Backend duty (§12) |
| AI9.2 | Display records used in the analysis | Tested | Sources list rendered (widget test) |
| AI9.3 | Display data collection dates | Tested | Source collectedAt and dataAsOf chip shown |
| AI9.4 | Display related DTCs | Tested | DTC cards and DTC sources (widget test P0171) |
| AI9.5 | Display relevant sensors | Tested | Sensor cards and sensor sources (widget test LTFT) |
| AI9.6 | Display supporting sensor readings | Tested | Sensor card value/min/max/avg |
| AI9.7 | Display evidence sufficiency | Tested | 'كفاية الأدلة' chip and insufficient-data notice (widget test) |
| AI9.8 | Display analysis confidence when available | Tested | 'الثقة' chip when confidence is sent |
| AI9.9 | Open referenced diagnostic sessions | Implemented | Session source/action opens DiagnosticRecordDetailsScreen (remote repository) |
| AI9.10 | Open referenced DTC details | Implemented | DTC source/card opens FaultDetailsScreen |
| AI9.11 | Open referenced maintenance records | Implemented | Maintenance source/card opens the maintenance centre |
| AI9.12 | Open relevant sensor charts | Tested | Sensor source opens the chart sheet (widget test) |
| AI9.13 | Open referenced health baseline results | Tested | Baseline action opens BaselineScreen (widget test) |
| AI9.14 | Distinguish confirmed data, history, possible causes, AI interpretation, general knowledge, missing information | Tested | 8 information kinds labelled; live vs historical tags |
| AI9.15 | Never invent sessions, codes, maintenance records or readings | Implemented | App never creates evidence; Backend rule §12(1) with citation validation |
| AI9.16 | When information is insufficient, explain the limitation and recommend data or tests | Tested | Insufficient-data notice + limitations + recommended tests rendered (widget test) |

## §10 Dynamic suggested questions

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI10.1 | Dynamic suggestions received from the Backend | Tested | getAssistantSuggestions (A12) with string/object items; server list replaces local (controller test); Requires Backend A12 for real data |
| AI10.2 | Suggestions differ per vehicle condition (not one fixed list) | Tested | Local suggestions derived from each vehicle's data; a vehicle without data gets only general questions (context builder tests) |
| AI10.3 | Situations: active fault, oil change approaching, baseline deviation, low health score, fault returned after repair | Tested | Active fault, returned fault, overdue maintenance, baseline deviation, low score, live data (context builder test) |
| AI10.4 | General fallback questions when vehicle-specific information is insufficient | Tested | General fallback questions labelled general |

## §11 Integration with existing tools

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI11.1 | 'Ask AI Assistant' on DTC details opens the vehicle's assistant with the fault attached | Tested | FaultDetailsScreen AskAssistantButton attaches the DTC and its freeze frames; attachment chips verified in widget test |
| AI11.2 | Vehicle dashboard | Implemented | ToolsHub tile 'المساعد الذكي للمركبة' (vehicle_dashboard) |
| AI11.3 | Diagnostic scanner | Implemented | DiagnosticScannerScreen results button (report, DTCs, freeze frames) |
| AI11.4 | Freeze frame details | Implemented | Faults screen freeze-frame section button |
| AI11.5 | Vehicle health history | Implemented | VehicleDiagnosticHistoryScreen app-bar button (latest 5 sessions) |
| AI11.6 | Diagnostic session details | Implemented | DiagnosticRecordDetailsScreen app-bar button (that session) |
| AI11.7 | Live data dashboard | Implemented | LiveDataScreen app-bar button (current snapshot) |
| AI11.8 | Sensor details | Implemented | Live value sheet button (sensor session summary + history) |
| AI11.9 | Maintenance center | Implemented | MaintenanceCenterScreen onAskAssistant (app bar + per-item menu) |
| AI11.10 | Vehicle health baseline | Implemented | BaselineScreen app-bar button |
| AI11.11 | Vehicle health score | Implemented | HealthScreen button (score + baseline) |
| AI11.12 | Notifications | Implemented | NotificationsScreen onAskAssistant chip |
| AI11.13 | Trip details | Implemented | Trip details sheet button |
| AI11.14 | PDF reports | Implemented | ReportsCenterScreen button (current diagnostic report) |
| AI11.15 | Reuse existing navigation, screens and services; no duplicates | Implemented | Single AskAssistantButton/openVehicleAssistant; existing navigation reused |

## §12 AI suggested actions

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI12.1 | Structured suggested actions returned by the Backend | Tested | AssistantAction parsing and rendering (widget test); generation is a Backend duty |
| AI12.2 | Map actions to existing approved functionality (12 example actions) | Implemented | 14 action types mapped to existing screens (runAssistantAction) |
| AI12.3 | Supported actions are predefined and allowlisted | Tested | AssistantActionType allowlist; unknown types not executed (widget test) |
| AI12.4 | Never execute arbitrary commands returned by the AI | Tested | Unknown/command actions rejected |
| AI12.5 | Never execute AI-generated content as code | Implemented | Markdown rendered as text only; no HTML/links/eval |
| AI12.6 | Never send arbitrary ECU commands | Tested | No ECU command action exists |
| AI12.7 | Never clear DTCs automatically | Tested | CLEAR_DTC not in the allowlist (widget test) |
| AI12.8 | Never modify maintenance information automatically | Tested | ADD_MAINTENANCE_RECORD only opens the screen after confirmation (widget test) |
| AI12.9 | Never modify vehicle information automatically | Implemented | No action edits vehicle data |
| AI12.10 | Explicit confirmation before actions that modify data | Tested | Confirmation required for start scan, record sensor, add maintenance (widget test) |
| AI12.11 | Validate action types and parameters | Tested | DTC, session id, sensor key, notification and compare validations (widget test) |
| AI12.12 | Referenced data belongs to the selected vehicle and authorised user | Tested | Ownership checks for DTC, session, notification and sources |
| AI12.13 | Respect existing safety requirements before diagnostic operations | Tested | START_DIAGNOSTIC_SCAN refused with the existing diagnoseBlockReason (widget test) |

## §13 User interface and experience

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI13.1 | Consistent design language; reuse components before creating new ones | Implemented | Existing components reused; new components only where none existed |
| AI13.2 | Assistant home: name, vehicle name, image, model, health score, fault count, OBD status, live availability, last scan date, suggestions, new conversation, previous conversations | Tested | Home shows assistant name, vehicle, image card, model, score, faults, OBD, live, last scan, suggestions, new conversation, conversations (widget home test) |
| AI13.3 | User and assistant messages | Tested | User and assistant bubbles (widget tests) |
| AI13.4 | Markdown: headings, lists, tables | Tested | Markdown headings, lists, tables (Markdown widget test) |
| AI13.5 | DTC code display and fault severity indicators | Tested | DtcCodeBadge cards and severity chip (widget test) |
| AI13.6 | Sensor reading visualisation | Tested | Sensor cards and charts (SensorSparkline) |
| AI13.7 | Evidence source references and suggested action buttons | Tested | Sources list and action buttons (widget test) |
| AI13.8 | Request processing indicators and streaming display | Tested | Phase labels and partial text while streaming (widget streaming test) |
| AI13.9 | Response cancellation (when supported) | Tested | Stop button cancels (widget streaming test) |
| AI13.10 | Retry, regenerate, copy and share | Implemented | Retry, regenerate, copy, share buttons; retry/regenerate tested in controller tests |
| AI13.11 | Appropriate automatic scrolling | Implemented | Auto-scroll to bottom on new messages or when near the bottom |
| AI13.12 | Context attachments: session(s), DTC(s), freeze frames, sensors, live snapshots, recorded data, maintenance, baseline reports, previous AI analysis, trips, diagnostic reports | Tested | Attach sheet offers all 13 attachment kinds from real records; chips verified in widget test |
| AI13.13 | Show attachments before sending and allow removing them | Tested | Chips visible and removable before sending (widget attachments test) |
| AI13.14 | Interactive components: DTC cards, sensor cards, maintenance cards, severity, session references, historical charts, action cards, health summaries | Tested | DTC, sensor, maintenance cards, severity, session references, charts, action buttons, health summary rendered |
| AI13.15 | UI states: loading, empty, error, offline, streaming, insufficient data, backend unavailable, live data unavailable, vehicle not selected, conversation not found, request cancelled | Tested | Loading, empty, error, offline, streaming, insufficient data, backend unavailable, live unavailable, vehicle not selected, not found, cancelled (widget and controller tests) |
| AI13.16 | Arabic and English according to the existing localisation architecture | Tested | AssistantStrings ar/en via Localizations (existing pattern); English widget test |
| AI13.17 | RTL and correct rendering of mixed Arabic, English, DTC codes and numbers | Tested | Per-block direction, LTR-isolated DTC codes (Markdown and English tests) |

## §14 Streaming responses

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI14.1 | Investigate SSE, WebSocket, HTTP streaming, plain HTTP; choose a mechanism | Implemented | SSE chosen, WebSocket/NDJSON rejected with reasons (Backend doc §8.1) |
| AI14.2 | Display generated content progressively | Tested | delta events appended progressively |
| AI14.3 | Display request processing status | Tested | status events → phase labels |
| AI14.4 | Handle network interruptions | Tested | Network errors and broken streams recovered via JSON with the same requestId |
| AI14.5 | Handle incomplete responses | Tested | Stream without done → STREAM_INCOMPLETE → recovery; incomplete state if unrecovered |
| AI14.6 | Support cancellation when available | Tested | Subscription cancel aborts the HTTP stream + A14 call |
| AI14.7 | Prevent duplicate messages during reconnection | Tested | Same requestId/Idempotency-Key, server ids replace local copies; no duplicates |
| AI14.8 | Preserve message ordering | Tested | seq ordering; duplicate seq ignored |
| AI14.9 | Handle request timeouts | Tested | First-byte, idle (STREAM_IDLE_TIMEOUT) and poll timeouts |
| AI14.10 | Handle stream termination errors | Tested | error event and stream errors mapped to failures with retry |
| AI14.11 | Fall back to standard non-streaming HTTP | Tested | 404/405/501 on stream → JSON; JSON reply on the stream endpoint converted |
| AI14.12 | No duplicate streaming infrastructure | Implemented | No streaming infrastructure existed; one SSE reader inside HealthBackendApi |
| AI14.13 | Streaming requirements documented in the Backend file | Implemented | AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md §8 |

## §15 Integration architecture

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI15.1 | Application → Backend API → context retrieval → Gemini → Backend → Application | Implemented | App → HealthBackendApi → Backend; Gemini only server-side (Backend doc §1, §11) |
| AI15.2 | Application responsibilities (17 listed) | Tested | Vehicle/conversation identification, attachments, live data, requests, display, errors and entry points implemented and covered by the new tests |
| AI15.3 | Backend responsibilities are not implemented in the app | Implemented | No storage, retrieval, prompting or Gemini code in the app |
| AI15.4 | No Backend database design | Implemented | No schema design in the documents |

## §16 Context management and token optimisation

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI16.1 | Do not send the complete vehicle history with every message | Tested | Requests carry ids and compact summaries only; recordings without samples (context and API tests) |
| AI16.2 | Send vehicle ID, conversation ID, message, selected session/maintenance/DTC/sensor references, optional live snapshot, optional screen context, language, request ID | Tested | MessageRequest.toJson fields verified in API test |
| AI16.3 | Local-only information sent with source, collection time and sync status | Tested | localRecords with source, collectedAt, syncStatus (API test) |
| AI16.4 | Document context retrieval, data selection, conversation context, summarisation, token optimisation, historical retrieval, duplicate prevention | Implemented | Backend doc §9 and §10 |

## §17 Security, privacy and accuracy

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI17.1 | Isolate information between vehicles | Tested | Vehicle isolation tests (controller and API) |
| AI17.2 | Isolate information between users | Requires Backend Implementation | Backend doc §3 R-AUTH-1 to R-AUTH-7; no auth flow in the app yet |
| AI17.3 | Verify user authorisation for the selected vehicle | Requires Backend Implementation | Backend doc §3; app handles 401/403 (API test) |
| AI17.4 | Prevent unauthorised access to conversations | Requires Backend Implementation | Backend doc §3 R-AUTH-3/4 (404 for foreign conversations) |
| AI17.5 | Protect Gemini API keys; no AI credentials in the app | Implemented | No AI key or SDK in the app; Backend doc §11 and §19 |
| AI17.6 | Reuse the existing authentication mechanism | Implemented | Same HealthApiConfig bearer token as existing health APIs |
| AI17.7 | HTTPS for Backend communication | Tested | HTTPS_REQUIRED when the base URL is not https (API test) |
| AI17.8 | Validate all Backend responses | Tested | Envelope, schema, vehicle/conversation checks (API tests) |
| AI17.9 | Never execute returned content or AI commands | Tested | Text-only Markdown; allowlisted actions |
| AI17.10 | Handle user notes and attached text safely | Tested | sanitizeUserText for titles, comments, notes (API and context builder tests) |
| AI17.11 | Prevent cross-vehicle context leakage | Tested | Same as AI3.3 |
| AI17.12 | Prevent unauthorised access to referenced records | Tested | Attachment and source ownership checks |
| AI17.13 | Never fabricate missing vehicle information | Tested | No invented values in the UI; Backend rule §12(1) |
| AI17.14 | Indicate the age of the data used in an answer | Tested | dataAsOf chip and source dates |
| AI17.15 | Indicate insufficient information | Tested | Insufficient-data notice |
| AI17.16 | Distinguish potential from confirmed causes | Tested | Possible cause label |
| AI17.17 | Never guarantee vehicle safety from AI output | Implemented | Permanent disclaimer on home and empty conversation; Backend rule §12(4) |
| AI17.18 | Recommend professional inspection for serious problems or weak evidence | Implemented | Disclaimer text recommends a technician; Backend rule §12(4) |
| AI17.19 | Backend treats messages, notes and records as untrusted; prompt-injection and access requirements documented | Implemented | Backend doc §19.3 (untrusted input, delimiting, no write tools, output validation) |

## §18 Response feedback

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI18.1 | Feedback categories: helpful, not helpful, incorrect, missing information | Tested | helpful, not_helpful, incorrect_information, missing_information (API test, feedback sheet) |
| AI18.2 | Optional written feedback | Tested | Optional comment ≤1000 chars sanitised (API test) |
| AI18.3 | Submit with vehicle ID, conversation ID, message ID, type, comment | Tested | Body has vehicleId, conversationId, messageId, feedbackType, comment (API test); Requires Backend A11 |
| AI18.4 | Reuse an existing feedback mechanism if one exists | Implemented | No existing feedback mechanism found (grep); added once to HealthBackendApi |

## §19 Backend requirements document

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI19.1 | `AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md` exists, independent and implementation-ready | Implemented | AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md |
| AI19.2 | All 20 service capabilities investigated and documented | Implemented | Backend doc §5 maps all 20 capabilities |
| AI19.3 | Endpoints adapted to the existing API architecture and conventions | Implemented | Backend doc §2 and §4 (health/vehicles/{v}/assistant, existing envelope, idempotency, paging) |
| AI19.4 | Every endpoint documents the 28 required fields | Implemented | Backend doc §7 A1-A14 with all 28 fields (A3-A6, A8-A15 reference common sections where identical) |
| AI19.5 | Contracts match the app models and API code | Tested | Contracts written from HealthBackendApi and ai_assistant.dart; API tests check the same shapes |
| AI19.6 | Vehicle context retrieval requirements (13 sources) without database design | Implemented | Backend doc §9 (13 sources) |
| AI19.7 | Every endpoint classified (existing, needs modification, new, optional) | Implemented | Backend doc §4 status column (A1-A14 New, A15 Optional) and §20 |
| AI19.8 | App handles unavailable endpoints gracefully | Tested | endpointUnavailable → backend-unavailable state, JSON fallback, local suggestions (widget and controller tests) |

## §20 Testing and quality assurance

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI20.1 | Conversation tests | Tested | TEST_REPORT.md Part 3 §16 (conversation rows) |
| AI20.2 | Vehicle context tests | Tested | TEST_REPORT.md Part 3 §16 (vehicle context rows) |
| AI20.3 | Live data tests | Tested | TEST_REPORT.md Part 3 §16 (live data rows); real vehicle in §22 |
| AI20.4 | Backend API integration tests (mocked) | Tested | TEST_REPORT.md Part 3 §16-§17 (simulated Backend) |
| AI20.5 | User interface tests | Tested | TEST_REPORT.md Part 3 §16 (UI rows) |
| AI20.6 | Regression tests | Tested | 464 pre-existing tests pass unmodified (Part 3 §18) |
| AI20.7 | Mock responses clearly identified as simulated | Implemented | Test files and TEST_REPORT.md Part 3 label all responses as simulated |
| AI20.8 | No claim of Backend integration without verification | Implemented | TEST_REPORT.md Part 3 §19: no real Backend integration |

## §21 Deliverables and documentation

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AI21.1 | AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md (20 topics) | Implemented | AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md |
| AI21.2 | AI_VEHICLE_ASSISTANT_IMPLEMENTATION.md (19 topics) | Implemented | AI_VEHICLE_ASSISTANT_IMPLEMENTATION.md §1-§21 |
| AI21.3 | CHANGELOG.md updated | Implemented | CHANGELOG.md 2026-12-03 entry |
| AI21.4 | TEST_REPORT.md updated | Implemented | TEST_REPORT.md Part 3 §15-§22 |
| AI21.5 | IMPLEMENTATION_PROGRESS.md updated (this part) | Implemented | This part |
| AI21.6 | Updated application source code | Tested | 8 new lib files, 18 modified; flutter analyze clean; 526 tests pass |

## §22 Acceptance criteria

| ID | Requirement | Status | Evidence |
|---|---|---|---|
| AIA1 | A dedicated AI assistant exists for each vehicle | Tested | AI3.1 |
| AIA2 | Vehicle context is correctly isolated | Tested | AI3.3, AI17.11 |
| AIA3 | Multi-turn conversations are supported | Requires Backend Implementation | Thread UI and follow-ups done; context across turns by the Backend (AI6.1) |
| AIA4 | Previous conversations can be retrieved when Backend support is available | Requires Backend Implementation | A2/A3/A6 client tested against simulated server; real endpoints not deployed |
| AIA5 | User questions are associated with the selected vehicle | Tested | AI3.4 |
| AIA6 | Diagnostic history can be used as conversation context | Tested | Session/DTC/report attachments sent (API and widget tests) |
| AIA7 | Maintenance history can be used as conversation context | Tested | Maintenance attachments sent (API test) |
| AIA8 | Historical sensor information can be used as conversation context | Tested | Sensor history and recordings attachments (context builder tests) |
| AIA9 | Live sensor information can be attached to questions | Requires Integration Testing | Live snapshot attached and sent (tests with injected values); real vehicle not tested |
| AIA10 | Freeze frame information can be used | Implemented | Freeze frame attachments from DTC details, faults and scanner |
| AIA11 | Vehicle Health Baseline integration is supported | Implemented | Baseline attachment, entry point and evidence opening (AI4.7, AI11.10, AI9.13) |
| AIA12 | Vehicle Health Score integration is supported | Implemented | Health score in overview, attachment and entry point |
| AIA13 | Historical fault correlation is supported through the Backend | Requires Backend Implementation | App submits multiple records; correlation by the Backend |
| AIA14 | Multiple diagnostic records can be attached | Tested | Up to 20 attachments incl. several sessions (controller attachments test) |
| AIA15 | Dynamic suggested questions are supported | Tested | AI10.1-AI10.4 |
| AIA16 | Evidence-based responses are supported | Tested | Rendering of sources, kinds, sufficiency (widget test); content requires the Backend |
| AIA17 | Referenced vehicle records can be opened | Tested | Sensor chart and baseline navigation (widget test); DTC/session/maintenance openers implemented |
| AIA18 | Structured suggested actions are supported | Tested | AI12.1 |
| AIA19 | Suggested actions are validated before execution | Tested | AI12.11-AI12.13 |
| AIA20 | A professional and functional user interface is provided | Tested | Widget tests at 360 px, no overflow |
| AIA21 | Arabic and English are supported | Tested | Arabic and English widget tests (English UI reachable only if the app locale is changed — existing app setting) |
| AIA22 | RTL layouts are supported | Tested | RTL widget tests |
| AIA23 | Streaming responses are supported when available | Requires Backend Implementation | SSE client tested against simulated server; Backend A8/A10 not deployed |
| AIA24 | All existing working functionality is preserved | Tested | AI2.3 |
| AIA25 | No duplicate functions, services or components are introduced | Implemented | AI2.4 |
| AIA26 | Gemini is not integrated directly into the application | Tested | AI2.14 |
| AIA27 | No Backend database architecture is designed | Implemented | AI2.16 |
| AIA28 | All required Backend API contracts are documented | Implemented | AI19.1-AI19.7 |
| AIA29 | All significant application changes are documented | Implemented | AI21.2-AI21.4 |
| AIA30 | All applicable tests are executed | Tested | flutter test 526 passed (464 existing unmodified + 62 new), flutter analyze clean |
| AIA31 | Backend-dependent functionality is clearly identified | Implemented | Backend doc §21, implementation doc §19, statuses in this part |
| AIA32 | Unverified functionality is clearly identified | Implemented | TEST_REPORT.md Part 3 §20-§22 |
| AIA33 | Fabricated data is never presented as genuine vehicle information | Tested | AI2.13 |
