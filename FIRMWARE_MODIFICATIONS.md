# Firmware Modifications — Freematics ONE+ Model B / firmware_v5 / telelogger

> **Status:** compile-verified with PlatformIO (`espressif32@5.2.0`). **5.2.0 was flashed to the user's ONE+ on 2026-12-05** and boots: protocol detection runs and correctly reports no vehicle on USB power (see `TEST_REPORT.md` §12, H1). The first car log (Golf Mk4, petrol) showed a reply-parsing bug, fixed in **5.2.1** (§54). 5.2.1 was flashed and tested on the Golf: the fix works, but the car still does not connect, because the co-processor rejects the K-Line compatibility commands.
>
> - **Part 1** (§1–§27) documents firmware **5.1.0**: BLE protocol v2, passthrough and fixes.
> - **Part 2** (§28–§53) documents firmware **5.2.0**: vehicle protocol detection, the Golf Mk4 issue, and build, installation and rollback.
> - **§54** documents firmware **5.2.1**: the K-Line `BUS INIT` reply fix found from the first car log.
>
> - **§55** documents firmware **5.3.0**: receive-only body signals (doors, lights). **Flashed to the user's ONE+ on 2026-12-17**; not tested with a car yet.
>
> Do not flash without reading §49–§53.

## 1. Overview of the original firmware

* **Build target actually used by the app:** `Freematics-master/firmware_v5/telelogger` (PlatformIO project, `board = esp-wrover-kit`, `framework = arduino`, `partitions = huge_app.csv`, `lib_extra_dirs = ../../libraries`). The other `firmware_v5/*` folders (`datalogger`, `can_sniffer`, `j1939_monitor`, test sketches) and `firmware`, `firmware_v2…v4` were **not modified**.
* **Architecture:** ESP32 main loop (`loop()` → `process()` every 1–5 s) reads 8 PIDs in tiers through the STM32 OBD co-processor (`COBD` over UART/SPI, ELM327-like AT dialect), plus GNSS, MEMS, storage (SD/SPIFFS), and a separate FreeRTOS `telemetry` task for Wi-Fi/cellular upload to Freematics Hub. A BLE GATT "SPP" server (`ble_spp_server.c`) receives ASCII commands on `0xFFE1` and replies on `0xFFE2`; `processBLE()` handles them.
* **Prior local changes (before this work):** DTC commands `03`/`DTCS?`/`DTC?`/`DTCS>`/`DTCCLR`/`02` (see `firmware_patch/`), `OBD_TIMEOUT_LONG` raised from 10 s to 30 s, and an attempted `PROTO_VAG_KW1281` enum value.

## 2. Reasons for the modifications

1. The firmware **did not compile** (missing comma in `utility/OBD.h`, introduced in commit `1740f7c`).
2. The BLE protocol could not supply what the spec requires: real freeze frames (Mode 02), pending (07) and permanent (0A) DTCs, multi-ECU attribution, VIN fallback (0902), Mode 06, protocol identification, firmware version and capability discovery.
3. Reliability defects: nested OBD transactions from `idleTasks()`, silent truncation of BLE replies longer than `MTU−3`, stale commands surviving a disconnect, `unsigned char` overflow in the UART receive buffer, missed `\r>` prompts split across reads.
4. Data-integrity defect: `01xx` returned a fabricated `0` for PIDs that were never read.
5. Safety: `DTCCLR` could be executed while driving.

## 3. Firmware version before modification

No version string existed. Identified as: upstream Freematics `telelogger` (firmware_v5) + local DTC patch; BLE application protocol **v1** (implicit). **The source did not build** (see §2.1).

## 4. Firmware version after modification

`FIRMWARE_NAME "telelogger"`, `FIRMWARE_VERSION "5.1.0"`, `BLE_PROTOCOL_VERSION 2` (reported by `VER?`). Superseded by **5.2.0** (Part 2, §29).

## 5. Modified files

| File | Lines (+/−) | Purpose |
|---|---|---|
| `Freematics-master/firmware_v5/telelogger/telelogger.ino` | +366 / −~40 | Version defines, safe/unsafe `processBLE`, v2 command handler |
| `Freematics-master/libraries/FreematicsPlus/utility/OBD.h` | +2 / −2 | Compile fix (missing comma) |
| `Freematics-master/libraries/FreematicsPlus/utility/ble_spp_server.c` | +40 / −4 | MTU-aware chunked replies, MTU reset & queue drain on disconnect, `ble_get_mtu()`, `ble_is_connected()` |
| `Freematics-master/libraries/FreematicsPlus/utility/ble_spp_server.h` | +4 | Prototypes |
| `Freematics-master/libraries/FreematicsPlus/FreematicsPlus.cpp` | +8 / −3 | `CLink_UART::receive()` fixes |

Note: the `FreematicsPlus` library is shared by all `firmware_v5` sketches; the library changes are bug fixes and additive APIs that do not change behaviour for other sketches except fixing the receive defects.

## 6. Newly created files

None in the firmware tree. Documentation: this file and `BLUETOOTH_PROTOCOL_SPECIFICATION.md`.

## 7. Explanation of every significant modification

### 7.1 `OBD.h` — compile fix
`PROTO_ISO11898_29B_250K = 0xF` lacked a trailing comma before the locally added `PROTO_VAG_KW1281 = 0x10`, breaking the build. The comma was added; the added enum value was **kept** (it is not used anywhere, and VAG KW1281 is not implemented by this firmware — selecting it would be passed to the co-processor as `ATSP 10`).

### 7.2 `telelogger.ino` — safe vs. unsafe BLE processing
`processBLE(int timeout, bool obdSafe = true)`. `OBD::idleTasks()` now calls `processBLE(0, false)`. Commands requiring the OBD link (`bleNeedsObdLink()`) received in the unsafe context are kept in a one-slot deferral (`blePendingCmd`) and executed at the next safe call; a second one is answered `ERR:BUSY`. This removes the nested-transaction defect for `01xx` and makes the new passthrough commands safe.

### 7.3 `telelogger.ino` — request tags
Optional `#<tag>:` prefix echoed in the reply for request/response matching.

### 7.4 `telelogger.ino` — new commands
`VER?`, `CAP?`, `STAT?`, `PROTO?`, `OBD <hex>`, `OBDH <hex>`, `UDS <hdr> <hex>` — see `BLUETOOTH_PROTOCOL_SPECIFICATION.md §8`. Passthrough is restricted to read-only services; Mode 04/08 are refused; UDS is restricted to services 0x19 01/02 and 0x22 on 7E0–7E7, 11-bit CAN only, no session/security changes, header restored to 7DF afterwards; `OBDH` always restores `ATH0`.

### 7.5 `telelogger.ino` — `01xx` integrity fix
Cached values are used only if read within 15 s; never-read PIDs no longer return `0`. Unsupported PIDs (per the co-processor PID map) and a down OBD link return `N/A`.

### 7.6 `telelogger.ino` — `DTCCLR` safety guard
Refused with `ERR:MOVING` if the last speed reading (≤ 15 s old) is > 0.

### 7.7 `telelogger.ino` — response buffer
400-byte stack buffer (`BLE_RESP_MAX`); responses are always `\r`-terminated even when truncated.

### 7.8 `ble_spp_server.c` — chunked replies
`ble_send_response()` splits replies into `MTU−3` (≥ 20) byte notifications with a 10 ms gap, only while connected, and always frees the command buffer. Previously the stack truncated long replies silently.

### 7.9 `ble_spp_server.c` — disconnect hygiene
On `ESP_GATTS_DISCONNECT_EVT`: MTU reset to 23 and queued commands of the old connection freed.

### 7.10 `FreematicsPlus.cpp` — `CLink_UART::receive()`
* Counter changed from `unsigned char` to `int` (buffers > 255 bytes overwrote themselves).
* The `\r>` prompt is searched from one byte before the new data, so a prompt split across two reads is detected instead of waiting for the full timeout.

## 8. Fixed functionality
Build; nested OBD transactions; truncated long replies; stale commands after reconnect; fabricated `0` PID values; UART receive overflow and missed prompts.

## 9. Newly implemented functionality
Firmware version reporting, capability discovery, runtime status, protocol identification, read-only passthrough for modes 01/02/03/05/06/07/09/0A with optional headers (multi-ECU attribution), experimental read-only UDS, request tags, chunked responses.

## 10. Bluetooth communication improvements
Tags, chunking, disconnect hygiene, deferral instead of corruption, `ERR:BUSY` back-pressure.

## 11. OBD-II communication improvements
No nested transactions; `OBDH` restores `ATH0` and `UDS` restores `ATSH 7DF` so the firmware's own polling (`COBD::readPID`, which searches `"41 "`) keeps working.

## 12. Diagnostic improvements
Pending/permanent DTCs, per-ECU attribution, real freeze frames, VIN via 0902, Mode 06, ECU names (0902/090A), odometer PID A6 when supported.

## 13. Live data improvements
Raw Mode 01 passthrough gives full-precision values for any supported PID (v1 returned firmware-normalised integers for 8 PIDs, e.g. control-module voltage truncated to whole volts) and multi-PID requests on CAN.

## 14. Modified existing commands
`01xx` (§7.5), `DTCCLR` (§7.6). All others unchanged. `02` intentionally unchanged (legacy, documented as not being freeze-frame data).

## 15. Newly introduced commands
`VER?`, `CAP?`, `STAT?`, `PROTO?`, `OBD`, `OBDH`, `UDS`.

## 16. Request and response structures
See `BLUETOOTH_PROTOCOL_SPECIFICATION.md` §2, §6–§8.

## 17. Communication protocol changes
Protocol v2 (additive): tags, `\n` inside multi-line replies, chunked notifications, structured `ERR:<code>` errors for new commands.

## 18. Backward compatibility
Fully backward compatible (see spec §10). No v1 command removed or changed in format. Old apps receive `N/A` instead of a fabricated `0` and `ERR:MOVING` instead of `OK` for a clear request while moving.

## 19. Required libraries and dependencies
| Component | Version used for verification |
|---|---|
| PlatformIO Core | 6.2.0 |
| Platform | `espressif32@5.2.0` (ESP-IDF 4.4.2, Arduino-ESP32 2.0.5 — matches the toolchain recorded in `firmware_v5/datalogger/.pio/build/esp32dev/idedata.json`) |
| Toolchain | `toolchain-xtensa-esp32 8.4.0+2021r2-patch3` |
| Libraries | Bundled: `Freematics-master/libraries/FreematicsPlus`, `httpd` (no external downloads) |

The repository's `platformio.ini` leaves `platform = espressif32` unpinned. **Recommendation:** pin `platform = espressif32@5.2.0` for reproducible builds (not changed in this work to avoid altering your build configuration).

## 20. Development environment setup
```bash
python3 -m pip install -U platformio   # or use ~/.platformio/penv
pio pkg install -g -p "platformio/espressif32@5.2.0"
```

## 21. Build instructions
```bash
cd Freematics-master/firmware_v5/telelogger
pio run
```
Verification build (pinned platform, without editing `platformio.ini`): a separate project config with the same settings plus `platform = espressif32@5.2.0` was used: `pio run -d <telelogger> -c <verify_platformio.ini>`.

## 22. Flashing / upload instructions (only with your explicit decision)
1. **Back up the firmware currently on the device first** (required for rollback):
   ```bash
   ~/.platformio/penv/bin/python ~/.platformio/packages/tool-esptoolpy/esptool.py --chip esp32 --port <PORT> read_flash 0 0x400000 telelogger_backup_$(date +%Y%m%d).bin
   ```
2. Connect the ONE+ via USB, identify the port (`pio device list`).
3. ```bash
   cd Freematics-master/firmware_v5/telelogger
   pio run -t upload --upload-port <PORT>
   pio device monitor -b 115200
   ```

## 23. Required device configuration
Unchanged: `config.h` defaults (`ENABLE_BLE 1`, `ENABLE_OBD 1`, `STORAGE STORAGE_SD`, `GNSS GNSS_STANDALONE`, Wi-Fi/cellular telemetry to `hub.freematics.com`). BLE name remains `FreematicsPlus`.

## 24. Installation verification procedure
1. Serial monitor shows boot, `OBD:OK` with ignition on.
2. From the app (Device Management screen) or a BLE terminal: `VER?` → `FW=telelogger 5.1.0;BLEP=2;…`; `CAP?` lists `TAGS=1`; `STAT?` shows `OBD=1` with ignition on.
3. `OBD 0100` returns a `41 00 …` line; `OBD 04` returns `ERR:DENIED`; `DTCCLR` while driving returns `ERR:MOVING`.
4. Run the app's comprehensive scan with the engine at idle and compare DTCs with a known scan tool.

## 25. Test results
| Test | Result | Evidence |
|---|---|---|
| Baseline build (before changes) | **FAILED** — `OBD.h:69 expected '}' before 'PROTO_VAG_KW1281'` | PlatformIO output |
| Build after compile fix only | PASS — RAM 52,208 B (15.9 %), Flash 1,508,961 B (48.0 %) | PlatformIO |
| Build with all changes | PASS — RAM 52,224 B (15.9 %), Flash 1,512,337 B (48.1 %); no warnings in modified sources | PlatformIO |
| Stack usage review | `bleHandleCommand` uses a 400 B response buffer + 256 B rx buffer on the Arduino loop task stack (8 KB); nested depth ≤ 2 (unsafe nested calls never run passthrough) | Code review |
| Physical hardware test | **NOT PERFORMED** | — |
| Vehicle test | **NOT PERFORMED** | — |
| App ↔ firmware protocol | Simulated with scripted responses in `test/diagnostic_scan_service_test.dart` (software simulation, not hardware) | `flutter test` |

## 26. Known issues and remaining limitations
* Co-processor support for `ATH1`, `ATDP/ATDPN`, multi-PID requests and `ATSH` with UDS requests on the Freematics OBD firmware is **unverified on hardware**; the app falls back (no headers / single PIDs / protocol unknown) when replies don't parse.
* Legacy `03` path (`COBD::readDTC`) still keeps max 6 codes from one ECU and can block the main loop up to 6 × `OBD_TIMEOUT_LONG` (30 s) when an ECU never answers. v2 apps don't use it.
* Deferred commands are answered within one main-loop cycle (≤ 1 s moving, up to 5 s stationary); during `initialize()` (boot/wake, possibly tens of seconds) BLE commands are not processed and the queue (4 slots) drops the oldest.
* `RESET_AFTER_WAKEUP 1` restarts the ESP32 after standby, which drops BLE; the app reconnects automatically.
* No firmware-side trip storage retrieval over BLE (data is logged to SD in the Freematics binary format; a BLE file transfer is a future feature).
* Manufacturer-specific modules (ABS/SRS/TPMS/BCM…) generally sit behind gateways/other IDs and need manufacturer data; not accessible with this firmware.

## 27. Rollback instructions
* **Source:** `git checkout <commit-before-this-work> -- Freematics-master/firmware_v5/telelogger Freematics-master/libraries/FreematicsPlus` (or `git revert` the commit). Note the pre-change source does not compile; to keep only the compile fix, restore everything except `utility/OBD.h`.
* **Device:** flash the backup taken in §22 step 1:
  ```bash
  ~/.platformio/penv/bin/python ~/.platformio/packages/tool-esptoolpy/esptool.py --chip esp32 --port <PORT> write_flash 0 telelogger_backup_YYYYMMDD.bin
  ```
* The new app keeps working with the old firmware in legacy mode (v1).

---

# Part 2 — Firmware 5.2.0: vehicle protocol detection

> Scope: the requirements in `Improve_Freematics_Firmware.md`. Analysis: `PROTOCOL_DETECTION_ANALYSIS.md`. Protocol status: `PROTOCOL_COMPATIBILITY_MATRIX.md`. BLE commands: `BLUETOOTH_PROTOCOL_SPECIFICATION.md` §8.7. Tests: `TEST_REPORT.md` Part 2.
>
> **Validation level:** the firmware compiles, and the detection logic passes host simulation tests. **Not flashed. Not tested on a Freematics device or on any vehicle, including the Golf Mk4.**

## 28. Firmware version before modification

`telelogger 5.1.0`, BLE protocol 2. This is the source in commit `3b60431` ("Add vehicle health platform, BLE protocol v2 and firmware 5.1.0"). A rollback image built from that commit is in `firmware_release/telelogger-5.1.0-rollback/` (§53).

## 29. Firmware version after modification

`telelogger 5.2.0`, BLE protocol **still 2**. The change is additive: new commands and new reply fields only. `VER?` → `FW=telelogger 5.2.0;BLEP=2;BUILD=…`.

## 30. Modified file paths

| File | Lines (+/−) | Purpose |
|---|---|---|
| `Freematics-master/firmware_v5/telelogger/telelogger.ino` | +700 / −15 | Detection engine (scheduling, persistence, log, recovery), 8 BLE commands, additive `STAT?`/`PROTO?`/`CAP?` fields, UDS 11-bit check, MEMS counter guard |
| `Freematics-master/libraries/FreematicsPlus/FreematicsOBD.cpp` | +210 / −15 | `COBD::init` options and result, `probePID`, `detectProtocol`, `getProtocol`, stale-input flush in `readPID` |
| `Freematics-master/libraries/FreematicsPlus/FreematicsOBD.h` | +23 / −1 | Declarations, `lastInit`, `detectKlineCompat` |
| `Freematics-master/libraries/FreematicsPlus/FreematicsBase.h` | +16 | `CLink::flushInput()`, `setIdleCallback()`, `progressSeen` |
| `Freematics-master/libraries/FreematicsPlus/FreematicsPlus.cpp` | +21 / −1 | `CLink_UART::receive()` idle callback and progress-text tracking; `CLink_UART::flushInput()` |
| `Freematics-master/libraries/FreematicsPlus/FreematicsPlus.h` | +2 | `CLink_UART::flushInput()` declaration |
| `Freematics-master/libraries/FreematicsPlus/utility/OBD.h` | +76 | Include guard; `OBD_INIT_RESULT`, `OBD_INIT_OPTIONS`, `OBD_INIT_REPORT`, detection candidate and callback types |

Not modified: `ble_spp_server.c/.h`, `config.h`, `platformio.ini`, the other `firmware_v5` sketches, and `firmware` to `firmware_v4`.

## 31. Newly created files

| File | Purpose |
|---|---|
| `Freematics-master/libraries/FreematicsPlus/utility/obd_detect.h` | Pure helper functions with no Arduino dependency: protocol table with per-protocol timing, reply classification, positive-response validation, reply excerpts, `ATDPN`/`ATDP` parsing, candidate lists, pass options |
| `firmware_tests/` (`test_harness.h`, `fake_coprocessor.h`, `obd_tests.cpp`, `engine_tests.cpp`, `stubs/`, `run_tests.sh`) | Host tests. They compile the real `FreematicsOBD.cpp` and the engine and command code extracted verbatim from `telelogger.ino`, run against a simulated co-processor and vehicle with virtual time. |
| `firmware_release/telelogger-5.2.0/` | Built images and `SHA256SUMS` (§48) |
| `firmware_release/telelogger-5.1.0-rollback/` | 5.1.0 images built from commit `3b60431` (§53) |

## 32. Modified functions

| Function | Change |
|---|---|
| `COBD::init(protocol, quick)` → `init(protocol, quick, opts = 0)` | Optional per-call options: probe timeout, attempts, retry delay, `0100` validation, adapter AT commands, retry mask. Stale input is flushed before every command. The outcome is recorded in `lastInit`. **Called without options it behaves as before** (`010D`, 1 s, 1–2 probes). |
| `COBD::readPID` | Flushes stale input before sending |
| `CLink_UART::receive` | Calls the idle callback about every 50 ms while waiting. Records the discarded progress text (`SEARCHING...`, `BUS INIT: ...`) in `progressSeen`. |
| `OBD::idleTasks` (telelogger) | MEMS accumulation stops at 250 samples, because detection calls it for seconds and the 8-bit counter would otherwise wrap |
| `initialize()` | `obd.init()` → `detRun(DET_MODE_BOOT)` |
| `process()` | Retry loop `obd.init(PROTO_AUTO, true)` on every cycle → scheduled rounds (`detDue()` + `detRun()`). Session loss `obd.init()` → `detRecoverSession()`. Handles `OBDRESET`. |
| `setup()` | Installs the link idle callback; loads the stored selection and the last working protocol from NVS |
| `bleProtocolQuery` (`PROTO?`) | Adds `SEL`, `CACHED`, `BUS`, `BITS` |
| `bleUdsRequest` (`UDS`) | The 11-bit CAN check uses the `ATDP` text (it accepted ATDPN `8`, which is 29-bit in the Freematics enum) |
| `bleHandleCommand` | `CAP?` lists the new commands; `STAT?` adds `DET`, `PROTO`; dispatches the 8 new commands |

## 33. Newly added functions

**Library (`COBD`, `CLink`):**
- `COBD::detectProtocol()`: one detection round over a candidate list. It adds a K-Line compatibility pass when a K-Line attempt showed signs of an ECU.
- `COBD::getProtocol()`: `ATDPN` plus `ATDP`.
- `COBD::probePID()`, `COBD::finishInit()`.
- `CLink::flushInput()`, `CLink::setIdleCallback()`, `CLink_UART::flushInput()`.

**`utility/obd_detect.h`:**
- `obdProtocolInfo`, `obdInitResultName`, `obdClassifyReply`, `obdReplyHasPid`, `obdExcerpt`.
- `obdParseDpn`, `obdCanBitsFromDescription`, `obdResultWeight`, `obdKlineEvidence`.
- `obdBuildCandidates`, `obdKlineCompatCandidates`, `obdPassName`, `obdOptionsFor`.

**`telelogger.ino`:**
- Engine: `detRun`, `detDue`, `detCallback`, `detConnected`, `detProtocolFromDescription`, `detResetSession`, `detRecoverSession`, `detLinkIdle`, `detLoadConfig`, `detProtocolAllowed`, `detLogNext`, `detSaveU8`, `detEraseKey`, `detReadVoltage`, `detProtoText`.
- Commands: `detStatus` (`DET?`), `detProtocols` (`PROTOS?`), `detLogDump`/`detLogFormat` (`DETLOG?`), `detRequest` (`DETECT`), `detSelect` (`PROTO=`), `detClear` (`PROTOCLR`), `detHint` (`PHINT=`), `detParseProtocol`.

## 34. Modified libraries or dependencies

- Only the bundled `FreematicsPlus` library was changed, and only additively. All new parameters default to the old behaviour. The other `firmware_v5` sketches using `COBD::init(protocol, quick)` compile and behave as before, except that stale replies are now flushed.
- No library was added, removed or replaced. No external dependency. Same platform `espressif32@5.2.0`.

## 35. Each modification: original behaviour, new behaviour, reason

| # | Area | Original behaviour (5.1.0) | New behaviour (5.2.0) | Reason |
|---|---|---|---|---|
| M1 | Probe timeout | 1 s for every protocol | Per protocol: CAN 1.5 s, KWP fast 3 s, 5-baud 6 s, automatic search 12 s | A 5-baud init needs about 2.3–3.0 s before the first answer |
| M2 | Probe request | `010D` (vehicle speed), success = any `"41 0D"` | `0100` (mandatory for every OBD-II ECU), validated: hex only, PID echo, at least 4 data bytes | Real ECU communication without depending on an optional PID; no false positives from progress text |
| M3 | Stale replies | Never drained. A late reply was read as the answer to the next command. | `flushInput()` before `ATZ`, `ATE0`, `ATH0`, `ATSP`, probes and PID reads | Desynchronisation after every K-Line timeout |
| M4 | Retry | Second probe immediately, while the first init could still be running | 2 probes per attempt with a bus-idle delay (K-Line 1–2.5 s). Only results that can change are retried (`retryMask`). | ELM-style adapters abort the current activity when a byte arrives; K-Line needs W5/P3 idle time |
| M5 | Protocol order | Co-processor automatic search only; `ATSP 0` never sent | Cached protocol → automatic search (`ATSP 0`) → CAN 11/500, 29/500, 11/250, 29/250 → KWP fast → KWP 5-baud → ISO 9141-2 → K-Line compatibility pass | The automatic search may skip a K-Line ECU or keep a stale stored protocol |
| M6 | Scheduling | `obd.init()` with `ATZ` on every loop cycle (about 1–2 s) while no ECU answered | Short round every 5 s. Full rounds at the first retry, then after 60, 120, 240 s and every 300 s. Immediate round on engine start (voltage ≥ 13.2 V, +0.8 V). | No ECU flooding, no endless loop, and fast connection when the engine starts |
| M7 | Persistence | None | NVS `OBD_PLAST` (last working protocol, never experimental) and `OBD_PSEL` (manual selection) | Faster, more reliable reconnection; manual override |
| M8 | Session loss | `obd.init()` (automatic search, 1 s), else "ECU OFF" | Same protocol with its own timing, then the automatic search with `ATSP 0`, else "ECU OFF" (unchanged path) | Recover K-Line sessions; reset a protocol stored by an earlier `ATSP` |
| M9 | Failure reason | `bool` only | 13 reasons (`OBD_INIT_RESULT`), response time and reply excerpt per attempt | Meaningful error reporting (spec §9, §11) |
| M10 | Observability | `STAT?` `OBD=0/1` only | `DET?` progress and result, `DETLOG?` (24-entry log), `PROTOS?`, extra `STAT?`/`PROTO?`/`CAP?` fields | Distinguish detecting, failed and connected in the app; troubleshooting |
| M11 | BLE during detection | Not processed during `initialize()` | Link idle callback answers BLE about every 50 ms; commands needing the link are deferred | The app stays responsive during a 60 s full round |
| M12 | Manual selection and tools | None (only `RESET`, which reboots) | `PROTO=`, `PROTOCLR`, `DETECT`, `DETECT FULL`, `OBDRESET`, `PHINT=` | Spec §7 |
| M13 | CAN bit width | ATDPN `6`/`8` treated as 11-bit (ELM numbering) | Taken from the `ATDP` text; the cached id is also derived from the text | Freematics enum: 8 = CAN 29/250, 9 = CAN 11/250 |
| M14 | VW KW1281 | Enum value only | Experimental manual option (`ATSP 10` + `010D`, 8 s); never automatic or cached | Possible access to pre-EOBD VAG ECUs; behaviour unverified |

## 36. Before and after code (significant changes)

**Detection instead of a single init (`telelogger.ino`):**
```cpp
// 5.1.0 — process(), runs every loop cycle while no ECU answers
  } else if (obd.init(PROTO_AUTO, true)) {
    state.set(STATE_OBD_READY);
    Serial.println("[OBD] ECU ON");
  }

// 5.2.0 — scheduled, bounded rounds (detDue: requested / engine start / 5 s short / back-off full)
  } else {
    uint8_t mode = detDue();
    if (mode != DET_MODE_NONE && detRun(mode) >= 0) {
      state.set(STATE_OBD_READY);
      Serial.println("[OBD] ECU ON");
    }
  }
```

**Session recovery (`telelogger.ino`):**
```cpp
// 5.1.0
    if (obd.errors >= MAX_OBD_ERRORS) {
      if (!obd.init()) {
        Serial.println("[OBD] ECU OFF");
// 5.2.0 — same protocol first, then the automatic search with "ATSP 0"
    if (obd.errors >= MAX_OBD_ERRORS) {
      if (!detRecoverSession()) {
        Serial.println("[OBD] ECU OFF");
```

**Probe and validation (`FreematicsOBD.cpp`, `COBD::init`):**
```cpp
// 5.1.0 — 1 s, immediate retry, any "41 0D" counts
	if (quick) {
		int value;
		if (!readPID(PID_SPEED, value)) return false;
	} else {
		for (byte n = 0; n < 2; n++) {
			int value;
			if (readPID(PID_SPEED, value)) {

// 5.2.0 — with options: protocol timing, recovery delay, validated 0100
		for (byte n = 0; n < attempts; n++) {
			if (n > 0 && opts->retryDelay) {
				// let the bus become idle (K-Line W5 / P3) before the next init
				for (uint32_t t = millis(); millis() - t < opts->retryDelay; ) { idleTasks(); delay(20); }
			}
			if (probePID(pid, timeout, minBytes, buffer, sizeof(buffer))) { success = true; break; }
			if (lastInit.result == OBD_INIT_REJECTED_CMD) break;
			if (opts->retryMask && !(opts->retryMask & (1 << lastInit.result))) break;
		}
```

**Stale replies (`FreematicsOBD.cpp`):**
```cpp
// 5.1.0
	m_state = OBD_DISCONNECTED;
	for (byte n = 0; n < 3; n++) {
		if (link->sendCommand("ATZ\r", buffer, sizeof(buffer), OBD_TIMEOUT_SHORT)) {
// 5.2.0
	m_state = OBD_DISCONNECTED;
	// discard stale bytes (a late reply from a previous attempt would
	// otherwise be read as the answer to ATZ and shift every later reply)
	link->flushInput();
	for (byte n = 0; n < 3; n++) {
```

**Per-protocol timing (`utility/obd_detect.h`, new):**
```cpp
//  id                       code         ... bus            init     baud    bits probe  n  retry recov retryMask        flags
{PROTO_ISO15765_11B_500K, "CAN11_500", ..., OBD_BUS_CAN,   "CAN",   500000, 11, 1500,  2, 200,  300,  OBD_RETRY_CAN,   A|M},
{PROTO_KWP2000_FAST,      "KWP_FAST",  ..., OBD_BUS_KLINE, "FAST",  10400,  0,  3000,  2, 1000, 1500, OBD_RETRY_KLINE, A|M|K},
{PROTO_KWP2000_5KBPS,     "KWP_5BAUD", ..., OBD_BUS_KLINE, "5BAUD", 10400,  0,  6000,  2, 2500, 2500, OBD_RETRY_KLINE, A|M|K},
{PROTO_ISO_9141_2,        "ISO9141",   ..., OBD_BUS_KLINE, "5BAUD", 10400,  0,  6000,  2, 2500, 2500, OBD_RETRY_KLINE, A|M|K},
{PROTO_VAG_KW1281,        "KW1281",    ..., OBD_BUS_KLINE, "5BAUD@01", 0,   0,  8000,  2, 3000, 3000, OBD_RETRY_KLINE, M|X|K},
```

**BLE during long waits (`FreematicsPlus.cpp`, `CLink_UART::receive`):**
```cpp
// 5.1.0
		if (len == 0) continue;
// 5.2.0
		if (len == 0) {
			if (idleCallback && millis() - lastIdle >= 50) { lastIdle = millis(); idleCallback(); }
			continue;
		}
```

**UDS 11-bit check (`telelogger.ino`, `bleUdsRequest`):**
```cpp
// 5.1.0 — ELM numbering: '8' is 29-bit 250k in the Freematics enum
  if (last != '6' && last != '8') return snprintf(out, outSize, "ERR:PROTOCOL");
// 5.2.0 — bit width from the ATDP text ("... (CAN 11/500)"), then the detected session, then ATDPN '6'
  int bits = obdCanBitsFromDescription(proto);
  if (!bits) bits = det.bits;
  ...
  if (bits != 11) return snprintf(out, outSize, "ERR:PROTOCOL");
```

## 37. Protocol detection improvements

- Bounded rounds with an explicit ordered candidate list. Each attempt uses the protocol's own initialization timing.
- The working protocol is cached and tried first; manual selection; an app hint per vehicle.
- Every success is validated with a real `41 00` reply. A success found by the automatic search is identified from the `ATDP` text.
- 13 failure reasons; the most informative one is kept as the round result (e.g. `BUS_INIT` beats `TIMEOUT`).
- Rounds can be aborted by `PROTO=`, `OBDRESET`, `DETECT FULL` or standby.

## 38. K-Line communication improvements

- 5-baud probe timeout of 6 s (was 1 s); fast init 3 s.
- Bus-idle delays between probes (1–2.5 s) and between protocols (1.5–2.5 s).
- No `ATZ` storm: at most one round every 5 s, and full rounds with back-off.
- Stale-reply flushing.
- `BUS INIT: ...ERROR` is recognised even after the link layer discarded the progress text.
- Compatibility pass (`ATKW0`: accept non-standard key bytes; `ATST FF`: longest ECU timeout) when a K-Line ECU showed signs of life. Whether the co-processor supports these is logged per attempt (`X=accepted/rejected`).
- Keep-alive, checksums and P1–P4 timing remain inside the co-processor (closed firmware).

## 39. CAN communication improvements

- Explicit attempts for all four ISO 15765-4 variants. Definitive answers (`NO DATA`, `CAN ERROR`) are not retried.
- CAN identifier length is taken from the `ATDP` text and reported in `PROTO?`/`DET?` `BITS`. This fixes the UDS gate and the app's CAN 11-bit test.
- A cached CAN protocol connects in a single 1.5 s attempt on the next start.

## 40. Volkswagen compatibility improvements

- Golf Mk4 (2002) petrol models use K-Line EOBD. They are covered by the K-Line timing, order, compatibility pass and caching above.
- Diesel models without EOBD may need VW KW1281. An experimental manual option exists (`PROTO=10`), clearly labelled and never automatic.
- Full VW diagnostics (measuring blocks, VW fault codes, address 0x01 KWP2000) are **not implemented**: they would need co-processor support or extra hardware (`PROTOCOL_COMPATIBILITY_MATRIX.md` §3).
- A broken K-Line in the radio harness is detected only as `TIMEOUT` on all K-Line attempts. The test procedure includes a pin-7 check.

## 41. Bluetooth communication changes

- 8 new commands, `STAT?`/`PROTO?`/`CAP?` extended with new fields, and BLE answered during detection. See `BLUETOOTH_PROTOCOL_SPECIFICATION.md` §4 and §8.7.
- Protocol version stays 2. No existing command or field changed meaning.

## 42. Timeout and retry changes

| Item | 5.1.0 | 5.2.0 |
|---|---|---|
| First answer (probe) | 1 s | CAN 1.5 s · KWP fast 3 s · 5-baud 6 s · automatic 12 s · KW1281 8 s |
| Probes per attempt | 2 (boot) / 1 (loop), no delay | 2, with 0.2 s (CAN) to 2.5 s (5-baud) between them, only for retryable results |
| Between protocols | — | 0.3 s (CAN) to 2.5 s (5-baud) |
| Between rounds | every loop cycle (about 1–2 s), each with `ATZ` | short round every 5 s; full rounds after 60/120/240 s, then every 300 s |
| Engine start | — | immediate round |
| Session loss | 1 × `obd.init()` | same protocol, then automatic search |
| Ignition off, full round | — | about 60 s total (simulation 59.7 s), all attempts bounded |

## 43. Backward compatibility

- **Vehicles that worked:** the boot round tries the cached protocol, or the 5.1.0 automatic search, first. A CAN vehicle connects in the first attempt (simulation: 695 ms). Library test `legacy_init_unchanged_for_can_vehicle`; engine test `boot_round_on_can_vehicle_connects_and_remembers_protocol`.
- **Other sketches:** `COBD::init()` without options is unchanged.
- **Apps:** old apps work with 5.2.0 (new fields are ignored, new commands unused). The new app works with 5.1.0 and hides the detection tools. Details: `BLUETOOTH_PROTOCOL_SPECIFICATION.md` §10.
- **Removed:** nothing. No function, command, file or library was deleted.

## 44. Build configuration

| Setting | Value |
|---|---|
| Project | `Freematics-master/firmware_v5/telelogger` (unchanged `platformio.ini`) |
| Platform | `espressif32@5.2.0` (ESP-IDF 4.4.2, Arduino-ESP32 2.0.5), pinned in a separate verification config |
| Board | `esp-wrover-kit`, `board_build.f_cpu = 160000000L`, `board_build.flash_mode = qio` (uploaded as `dio`, see §50), `board_build.partitions = huge_app.csv` |
| Libraries | `lib_extra_dirs = ../../libraries` (bundled FreematicsPlus, httpd) |
| `config.h` | unchanged (`ENABLE_OBD 1`, `ENABLE_BLE 1`, …) |

## 45. Compilation results (2026-12-02)

| Build | Result | RAM | Flash | `firmware.bin` SHA-256 |
|---|---|---|---|---|
| 5.1.0 (commit `3b60431`, rollback image) | SUCCESS | 52,224 B (15.9 %) | 1,512,497 B (48.1 %) | `ff09c5a1bb322449c478e1d3922e1dffab632d8b8c7e846eb1e3703aa499e9c9` |
| **5.2.0** | **SUCCESS** | **53,720 B (16.4 %)** | **1,524,429 B (48.5 %)** | `40403f1b0fd1ed7b0dbabd01d92035b3ccca504337deba0aec0cbe6bbd450309` |

- Cost of 5.2.0 over 5.1.0: +1,496 B RAM and +11,932 B flash.
- The 160 B difference from the 5.1.0 figure in §25 comes from the longer source path compiled into assert strings (the rollback was built from an exported copy).
- Host tests: library 33 tests / 191 checks, engine 20 tests / 246 checks, 0 failures (`TEST_REPORT.md` Part 2).

## 46. Known limitations

- **No hardware or vehicle test.** Every timing value is derived from the ISO standards and the code, not from measurements on this device.
- The co-processor firmware is closed. Its automatic-search order, `ATKW0`/`ATST`/`ATIIA` support and KW1281 behaviour are unknown; the log records `OK` or `?` per command.
- No J1850 transceiver. J1850 vehicles cannot be read.
- A full round on a silent K-Line vehicle takes about 60 s. During it, OBD-dependent BLE commands are deferred (status commands still work).
- The detection log is in RAM (24 entries) and is lost at reboot or standby restart (`RESET_AFTER_WAKEUP`).
- The ignition-start trigger needs a charging voltage (≥ 13.2 V). Ignition-on without starting the engine is found by the regular 5 s rounds.
- `COBD::init` keeps the upstream behaviour of presetting the PID map to "all supported" for ranges the ECU did not answer. `DET?` therefore reports only PIDs 01–20.

## 47. Required physical tests

See `TEST_REPORT.md` §12–§13: hardware smoke test, regression on a CAN vehicle that worked with 5.1.0, the Golf Mk4 2002 procedure, the K-Line and CAN protocol matrix, and the recovery, ignition and BLE tests. Until those pass, every protocol stays **Implemented but Requires Physical Testing**.

## 48. Build instructions and generated binaries

**Environment:**
- PlatformIO Core 6.x (`~/.platformio/penv/bin/pio`) with `espressif32@5.2.0`. Install it with `pio pkg install -g -p "platformio/espressif32@5.2.0"`.
- Python 3 (bundled with PlatformIO).
- A USB driver for the ONE+ (CP210x/CH340, depending on the unit).

**Build:**
```bash
cd Freematics-master/firmware_v5/telelogger
pio run          # uses platformio.ini (platform not pinned)
```
For a reproducible build, use a copy of `platformio.ini` with `platform = espressif32@5.2.0`, `src_dir` set to the telelogger folder and `lib_extra_dirs` set to `Freematics-master/libraries`:
```bash
pio run -d Freematics-master/firmware_v5/telelogger -c <pinned-copy>.ini
```

**Host tests (no hardware):**
```bash
sh firmware_tests/run_tests.sh
```

**Binaries (already built, `firmware_release/telelogger-5.2.0/`):**

| File | Flash offset | Size | SHA-256 |
|---|---|---|---|
| `bootloader.bin` | `0x1000` | 18,880 | `49baff781abe54302d0280c217795134f33a8fde13d7c4baf59f8d5928a563f7` |
| `partitions.bin` (huge_app) | `0x8000` | 3,072 | `d90b0f480968f1cde746d7d8746261b38ec098b63c7f45b1aa23698cca4a2236` |
| `boot_app0.bin` | `0xe000` | 8,192 | `f94c5d786a7a8fab06ac5d10e33bf37711a6697636dc037559ea19cc410a17f0` |
| `firmware.bin` | `0x10000` | 1,530,208 | `40403f1b0fd1ed7b0dbabd01d92035b3ccca504337deba0aec0cbe6bbd450309` |

Check the files before flashing:
```bash
cd firmware_release/telelogger-5.2.0 && shasum -a 256 -c SHA256SUMS
```

## 49. Backup of the firmware currently on the device (required before flashing)

1. Connect the ONE+ by USB and find the port: `pio device list` (e.g. `/dev/cu.usbserial-XXXX`).
2. Read the **whole 4 MB flash**. This includes the NVS settings: Wi-Fi, APN and the stored protocol.
   ```bash
   ~/.platformio/penv/bin/python ~/.platformio/packages/tool-esptoolpy/esptool.py --chip esp32 --port <PORT> --baud 460800 read_flash 0 0x400000 telelogger_backup_$(date +%Y%m%d).bin
   ```
3. Verify the backup: the file must be exactly 4,194,304 bytes. Note its SHA-256 (`shasum -a 256 <file>`) and keep it somewhere outside the device.

**Field note (2026-12-05, the user's unit):**
- `flash_id` reports **16 MB** of flash (Winbond, device `4018`), not 4 MB. A full backup is `read_flash 0 0x1000000` and must be 16,777,216 bytes.
- The unit's USB-serial chip is a **CH340** (`1a86:7523`) on macOS's built-in driver. A single long `read_flash` fails with `Corrupt data, expected 0x1000 bytes but received …`, at 460800 and at 115200 baud alike.
- `firmware_release/flash_backup.sh` works around this: it reads 128 KB pieces (each MD5-checked by esptool), retries a failed piece up to 10 times, then joins them. About one piece in ten needed one retry. Run it with `caffeinate -i sh firmware_release/flash_backup.sh [PORT]`; a full 16 MB backup takes roughly 30–40 minutes.

## 50. Flashing procedure (only after your explicit approval)

**Option A, from the built images (no rebuild):**
```bash
cd firmware_release/telelogger-5.2.0
~/.platformio/penv/bin/python ~/.platformio/packages/tool-esptoolpy/esptool.py --chip esp32 --port <PORT> --baud 921600 --before default_reset --after hard_reset write_flash -z --flash_mode dio --flash_freq 40m --flash_size detect 0x1000 bootloader.bin 0x8000 partitions.bin 0xe000 boot_app0.bin 0x10000 firmware.bin
```
The `qio` setting in `platformio.ini` is uploaded as `dio` by this platform version (`_get_board_flash_mode`). This matches what `pio run -t upload` does.

**Option B, from source:**
```bash
pio run -d Freematics-master/firmware_v5/telelogger -c <pinned-copy>.ini -t upload --upload-port <PORT>
```

The NVS partition is not written by either option, so the stored settings are kept.

**Field note (2026-12-05):** on the CH340 unit, Option A was run at `--baud 115200` instead of 921600 and succeeded: all four parts `Hash of data verified`, about 90 s for `firmware.bin`. esptool prints a warning that the bootloader image is hash-protected, so its flash-size header is left unchanged; this is expected and the same as `pio run -t upload`. The user chose to skip the §49 backup because they already hold one on another machine.

## 51. Installation and protocol detection verification

1. Open the serial monitor: `pio device monitor -b 115200`. Expect the boot lines and `[DET] selection:0 last:0` (or the stored values), then `[DET] round 1 (BOOT) …`.
2. Check the app's Device management screen:
   - the firmware card shows `telelogger 5.2.0 • بروتوكول v2`;
   - the card "الاتصال بالمركبة وكشف البروتوكول" (vehicle connection and protocol detection) appears without the "update firmware" notice.
3. With no vehicle (device on USB power): the phase must **not** show "connected to the vehicle". `DET?` should show `DET=FAILED`, `ECU=0` and a `LAST` reason (`TIMEOUT`, `UNABLE` or `NO_ADAPTER`, depending on whether the co-processor is powered).
4. On a CAN vehicle that worked with 5.1.0 (ignition on):
   - `DET?` shows `DET=OK;ECU=1;ACTIVE=6` (or 7/8/9);
   - `PROTO?` shows `BUS=CAN;BITS=11|29`;
   - live data, DTC reading and VIN work as before;
   - after a reboot, `DETLOG?` shows a single `CACHED` attempt.
5. Tools: "Retry" answers `OK:CONNECTED` while connected. "Reset session" reconnects within a few seconds. "Export detection log" produces the report.
6. Then follow `TEST_REPORT.md` §13 for the Golf Mk4 (R1) and the protocol tests (R2–R11).

## 52. Troubleshooting

| Symptom | Likely cause | What to do |
|---|---|---|
| `LAST=NO_ADAPTER` | Co-processor not answering (power, wiring, co-processor fault) | Re-seat the device in the OBD port; power-cycle; check `CAP?` `DEV` |
| All K-Line attempts `TIMEOUT`, voltage ≈ 12 V | Ignition off, or no K-Line on pin 7 (Mk4 radio harness) | Ignition ON (position II). Check pin 7 continuity / an aftermarket radio. Try a known-good scan tool. |
| `BUS_INIT` on KWP/ISO attempts | ECU present but the init failed (key bytes, timing) | Run "Full detection". Check the `KCOMPAT` attempts; if `X=0/3`, the co-processor rejects `ATKW0`/`ATST`. Export the log. |
| `DATA_ERROR` | Checksum or noise on the K-Line | Check the connector; engine off; retry |
| `PROTO_REJECTED` for 10 (KW1281) | Co-processor does not implement KW1281 | Return to automatic detection (`PROTOCLR`) |
| Connected, then `ECU OFF` | Ignition switched off / ECU sleep | Normal: standby; the next round runs after wake |
| Detection never stops on a car that worked | Wrong manual selection stored | "Clear stored protocol" (`PROTOCLR`) |
| App shows "update firmware" | Device still on 5.1.0 | Flash 5.2.0 (§50), or keep using it in compatibility mode |

## 53. Rollback procedure

1. **Full restore of the device as it was** (recommended). Use the backup from §49:
   ```bash
   ~/.platformio/penv/bin/python ~/.platformio/packages/tool-esptoolpy/esptool.py --chip esp32 --port <PORT> --baud 460800 write_flash 0 telelogger_backup_YYYYMMDD.bin
   ```
2. **Back to 5.1.0 without a backup.** Use the images built from commit `3b60431` in `firmware_release/telelogger-5.1.0-rollback/` with the same command as §50, Option A.
   - `firmware.bin` SHA-256: `ff09c5a1…a17f0`. The other three files are identical to 5.2.0.
   - NVS keys `OBD_PSEL`/`OBD_PLAST` remain, but 5.1.0 ignores them.
3. **Source rollback:**
   ```bash
   git checkout 3b60431 -- Freematics-master/firmware_v5/telelogger Freematics-master/libraries/FreematicsPlus
   ```
   - Delete `utility/obd_detect.h` only if you want the tree exactly as in 5.1.0; 5.1.0 does not include it. Per the project rules, nothing was deleted during this work.
4. `Freematics-master/firmware_v5/telelogger/telelogger.bin` (380,176 B, SHA-256 `db66a796…c7d3`) is a prebuilt binary that came with the vendor tree. Its version and build settings are unknown, so it is **not** recommended for rollback.
5. The app works with every one of these firmware versions (compatibility mode for 5.1.0 and older).

## 54. Firmware 5.2.1 — K-Line "BUS INIT" reply fix (2026-12-05)

**Evidence.** The log exported from the app on the user's Golf Mk4 (petrol, 5.2.0) had 15 failed rounds:
- CAN attempts answered `NO DATA`, as expected for this car;
- every K-Line attempt (KWP fast, KWP 5-baud, ISO 9141-2) logged `BUS_ERROR` with the excerpt `BUS|INIT:|...ERROR`;
- every full round had 8 attempts and **no `KCOMPAT` attempt**.

**Cause.** `obdExcerpt()` turns line breaks into `|`, so the co-processor sent `BUS INIT: ...ERROR` with line breaks between the words, in one piece together with the prompt. Two checks then missed it:
- `CLink_UART::receive()` checks for the prompt before the `...` progress text, so it never set `LINK_PROGRESS_BUS_INIT`;
- `obdClassifyReply()` looked for the exact text `BUS INIT`, so it fell through to the generic `ERROR` branch (`BUS_ERROR`).

`BUS_ERROR` is not in `OBD_RETRY_KLINE` and is not K-Line evidence (`obdKlineEvidence()`). So neither the per-attempt retry nor the compatibility pass (`ATKW0`, `ATST FF`) ever ran. That pass exists for VW-style ECUs whose 5-baud key bytes a standard ELM327-style adapter rejects.

**Change.**

| File | Change |
|---|---|
| `libraries/FreematicsPlus/utility/obd_detect.h` | New `obdIsGap()` / `obdContainsWords()`: each space in the pattern matches any run of spaces, CR or LF. `obdClassifyReply()` uses it for every multi-word text (`BUS INIT`, `DATA ERROR`, `RX ERROR`, `NO DATA`, `CAN ERROR`, `BUS ERROR`, `FB ERROR`, `BUS BUSY`). |
| `libraries/FreematicsPlus/FreematicsPlus.cpp` | Includes `utility/obd_detect.h`. `CLink_UART::receive()` detects `BUS INIT` progress with `obdContainsWords()`. |
| `firmware_v5/telelogger/telelogger.ino` | `FIRMWARE_VERSION` `5.2.1` and a header note. No command or reply format changed. |
| `firmware_tests/fake_coprocessor.h` | `SimCoproc::splitBusInit` reproduces the field reply. The fake link mirrors the new progress check. |
| `firmware_tests/obd_tests.cpp` | 5 new tests: `classify_texts_split_over_lines`, `contains_words_matching_rules`, `split_bus_init_reply_is_kline_evidence`, `detect_compat_pass_runs_after_split_bus_init_reply`, `detect_split_bus_init_without_ecu_ends_with_reason`. |

**Validation.**
- Host tests: library 38 tests / 219 checks, engine 20 tests / 246 checks, 0 failures. In simulation, the split reply now leads to the `KCOMPAT` pass, which connects a car with non-standard key bytes. With no ECU at all, the round ends after 10 attempts (about 60 s) with reason `BUS_INIT`.
- PlatformIO build (`espressif32@5.2.0`, pinned config): RAM 53,720 B (16.4 %), Flash 1,524,633 B (48.5 %), +204 B over 5.2.0, no warnings.
- **Flashed and tested on the Golf (2026-12-05):** the fix works, and the compatibility pass now runs. But the co-processor **rejects `ATKW0` and `ATST FF`** (`ok/rejected=0/3`), and the Golf still does not connect. See `TEST_REPORT.md` §12, second vehicle log.

**Images** (`firmware_release/telelogger-5.2.1/`, flash with the §50 Option A command from that folder, `--baud 115200` on the CH340 unit):

| File | Offset | Size | SHA-256 |
|---|---|---|---|
| `bootloader.bin` | `0x1000` | 18,880 | `49baff781abe54302d0280c217795134f33a8fde13d7c4baf59f8d5928a563f7` (same as 5.2.0) |
| `partitions.bin` | `0x8000` | 3,072 | `d90b0f480968f1cde746d7d8746261b38ec098b63c7f45b1aa23698cca4a2236` (same as 5.2.0) |
| `boot_app0.bin` | `0xe000` | 8,192 | `f94c5d786a7a8fab06ac5d10e33bf37711a6697636dc037559ea19cc410a17f0` (same as 5.2.0) |
| `firmware.bin` | `0x10000` | 1,530,400 | `4750c281599cd562b68ea1b172ae1c48f4f5d83c709efff09f91bcb77db00223` |

**Rollback.** Flash `firmware_release/telelogger-5.2.0/` the same way. The stored settings (NVS) are not touched.

## 55. Firmware 5.3.0 — receive-only body signals (doors, lights), 2026-12-17

**Request.** Show in Driving Mode that a door is open or the lights are on. Receiving only; no control command.

**Why a firmware change is needed.** Doors and lights are not in standard OBD-II. Where the car shares them, they are
periodic frames on its CAN bus. 5.2.1 only sends diagnostic requests and reads the replies. It never reads other frames.

**Design.**

| Topic | Decision | Reason |
|---|---|---|
| Listening | `ATH1`, `ATM1`, read lines, `ATM0`, `ATH0` | These are the co-processor commands used by `COBD::sniff()` |
| Transmission | None. No header, filter, PID or CAN message is sent while listening | Receive only |
| `ATCF` / `ATCM` filters | **Not used** | A public report (stanleyhuangyc/Freematics issue 127) describes units that lock up after some masks, and a filter left behind could hide the `7E8` replies. IDs are filtered in software |
| When | 400 ms window, at most every 1.5 s, only between OBD cycles, never inside a transaction | Live data, trips and DTC reads keep working |
| Who decides | The app adds up to 6 CAN IDs. Listening stops 15 s after the app's last `MON…` command | No cost when Driving Mode is closed |
| Meaning of bits | Decided in the app per vehicle, not in the firmware | Every manufacturer uses its own layout, and a new car needs no new flash |
| Safety net | If OBD errors appear right after listening, listening is turned off first (`ERR=CONFLICT`). If the co-processor does not leave listening mode, the session is reset | Existing functions have priority |
| Non-CAN cars | Refused with `ERR:NOT_CAN` | K-Line carries no broadcast of doors |

**Unverified until a hardware test.** The exact text of a received frame is not documented by Freematics. The parser
accepts the plausible forms, rejects everything ambiguous, and `MONRAW?` returns the raw lines for diagnosis.

**Change.**

| File | Change |
|---|---|
| `firmware_v5/telelogger/telelogger.ino` | `FIRMWARE_VERSION` `5.3.0`. New block "Receive-only body signals" after the detection engine: `monParseLine`, `monListen`, `monLeave`, `monPoll`, `monWait`, `monCommand` and helpers. `process()` listens in its existing waiting loop, and calls `monOnObdErrors()` before a session recovery. `CAP?` advertises `MON?`. |
| `firmware_tests/fake_coprocessor.h` | Simulated bus frames, `ATM1`/`ATM0`, a co-processor that ignores the stop |
| `firmware_tests/engine_tests.cpp`, `run_tests.sh` | 14 new tests on the extracted block |

The FreematicsPlus library, existing commands and replies are unchanged. If the app sends no `MON` command, the device behaves as 5.2.1.

**Limits.**
- Works while the device has a CAN session with the ECU. With the ignition off the device sleeps, as before.
- The 115,200 baud link cannot carry every frame of a busy 500 kbit/s bus. A periodic door frame is expected to be seen in most windows; one that is missed keeps the last state for up to 10 s.
- At most 6 identifiers at once.

**Validation.** Host simulation, build, and boot on the device: `TEST_REPORT.md` Part 36. No car yet. +400 B RAM and +3,996 B flash over 5.2.1, plus about 3 KB of heap after the first scan.

**Images** (`firmware_release/telelogger-5.3.0/`, flash with the §50 Option A command from that folder, `--baud 115200` on the CH340 unit):

| File | Offset | Size | SHA-256 |
|---|---|---|---|
| `bootloader.bin` | `0x1000` | 18,880 | same as 5.2.1 |
| `partitions.bin` | `0x8000` | 3,072 | same as 5.2.1 |
| `boot_app0.bin` | `0xe000` | 8,192 | same as 5.2.1 |
| `firmware.bin` | `0x10000` | 1,534,400 | `4151469572d2808365c2e9378e4caf38ca29eb50fb2c48f100c838c8a452d210` |

**Flashed (2026-12-17, at the user's request).** Full 16 MB backup first (about 30 minutes with `flash_backup.sh`); its program area is byte-identical to the 5.2.1 image. Then Option A at 115200 baud: all four parts `Hash of data verified`.

**Rollback.** Flash `firmware_release/telelogger-5.2.1/` the same way. Stored settings (NVS) are not touched.

## 56. Firmware 5.3.1 — a running engine keeps the device awake when parked, 2026-12-19

**Request.** The device went into standby 3 minutes after the car stopped, even with the engine running (owner's decision on 2026-12-19: keep it awake while the engine runs).

**Cause.** Upstream `process()` puts the device in standby when `STATIONARY_TIME_TABLE` (`{10, 60, 180}` s) runs out. Its timer
(`lastMotionTime`) was refreshed only by an OBD or GPS speed of 2 km/h or more. The motion sensor does not refresh it (that code is under
`#if 0`), and engine speed was not used. So a car parked with its engine running (a workshop check, waiting with the A/C on) went into standby after 180 s.

**Change.**

| File | Change |
|---|---|
| `firmware_v5/telelogger/telelogger.ino` | `FIRMWARE_VERSION` `5.3.1`. New `obdShowsActivity()` before `processOBD()`: speed ≥ 2 km/h **or** RPM ≥ `ENGINE_RUNNING_RPM` (400) read within the last `ENGINE_RPM_MAX_AGE` (10 s). `processOBD()` uses it to refresh the timer. |
| `firmware_tests/engine_tests.cpp`, `run_tests.sh` | The function is extracted (`host-test-extract: activity`) and covered by 4 tests: speed, idle, engine off or cranking, stale RPM and the `millis()` wrap |

No command or reply changes. GPS speed still counts as before.

**Behaviour now.**
- Driving, or parked with the engine running: no standby.
- Engine off, ignition on (0 rpm): standby after 180 s, as before.
- Ignition off: the ECU stops answering, so `ECU OFF` and standby come at once, as before.
- A car that does not report RPM (PID `0C`): unchanged, speed only.
- 400 rpm is below every normal idle and above cranking speed (about 200–300 rpm).

**Validation.** Host tests: 38 + 38 tests, 0 failures. Build with `espressif32@5.2.0`: RAM 54,120 B, Flash 1,528,693 B. **Not flashed or tested on a car yet.**

**Images** (`firmware_release/telelogger-5.3.1/`, flash as in §55):

| File | Offset | SHA-256 |
|---|---|---|
| `bootloader.bin` | `0x1000` | same as 5.3.0 |
| `partitions.bin` | `0x8000` | same as 5.3.0 |
| `boot_app0.bin` | `0xe000` | same as 5.3.0 |
| `firmware.bin` | `0x10000` | `46e08ea4e435d3beca22790d32f6cf549e01290451ffa884f23f49ea796d8961` |

**Rollback.** Flash `firmware_release/telelogger-5.3.0/`.

## 57. Firmware 5.4.0 — watchdog, standby power, verified clear, no upload, 2026-12-22

One release for audit items DS-13, DS-17 (device part), DS-18 and DS-35, so the device is flashed once.

| Area | Before | Now |
|---|---|---|
| Hung main loop | Stayed hung until unplugged | The device restarts after 120 s without a pass through `processBLE()`. `STAT?` gains `RST` (last reset reason). |
| Standby | Full CPU speed, fast BLE advertising | CPU at 80 MHz, advertising every 500 ms |
| Low car battery | Never slept | Below 12.0 V for 5 minutes in standby (11.5 V while a phone is connected): deep sleep. The voltage is checked once a minute, and the device starts again when it has risen by 0.8 V. |
| Standby without a motion sensor | Endless `delay()`, no BLE | BLE stays available; wakes at `JUMPSTART_VOLTAGE` |
| `DTCCLR` | Replied `OK`, then cleared later without a new check | Reads the speed, clears at once and reports the car's answer: `OK`, `ERR:MOVING`, `ERR:REFUSED`, `ERR:TIMEOUT` or `ERR:NO_OBD` |
| `processOBD()` | Index arithmetic could leave `obdData[]` and its counters | `nextPidOfTier()` stays inside the table. Order: all of tier 1, then one slower PID per cycle, tier 2 in turn and one of tier 3 after each pass through tier 2. |
| Upload to a server | Compiled in; started once a network was set | Not compiled (`ENABLE_TELEMETRY 0` in `config.h`); the cellular module stays off |
| `WPWD?` | Value | `SET` or `-` |

**App.** `clearFaultCodes()` explains `ERR:REFUSED`. After `ERR:TIMEOUT` it reads the codes to find out. It works with older firmware as before.

**Limits.**
- The voltage input is not calibrated, so the thresholds may be off by some tenths of a volt.
- In deep sleep the app cannot connect until the engine starts or the device is plugged in again.
- A knock of 0.4 g still wakes the device from standby for about 180 s.
- Boards with `devType` 12 or lower do not use deep sleep.

**Validation.** Host tests: 38 + 47 tests, 0 failures. App: 1,642 tests, 0 failures. Build with `espressif32@5.2.0`: RAM 44,080 B, Flash 1,227,037 B (smaller because the upload code is gone). **Not flashed. Current, deep sleep, wake-up and clearing are not tested on hardware.**

**Images** (`firmware_release/telelogger-5.4.0/`, flash as in §55):

| File | Offset | SHA-256 |
|---|---|---|
| `bootloader.bin` | `0x1000` | same as 5.3.1 |
| `partitions.bin` | `0x8000` | same as 5.3.1 |
| `boot_app0.bin` | `0xe000` | same as 5.3.1 |
| `firmware.bin` | `0x10000` | `42991e00f0f05d1bd2b137a85079ef31850a04ab5e3065cdaa52460c44902ba7` |

**Rollback.** Flash `firmware_release/telelogger-5.3.0/`.
