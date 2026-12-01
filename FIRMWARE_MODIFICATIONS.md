# Firmware Modifications — Freematics ONE+ Model B / firmware_v5 / telelogger

> **Status:** compile-verified with PlatformIO (`espressif32@5.2.0`). **Not flashed and not tested on hardware or a vehicle.** Do not flash without reading §22–§24 and §27.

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

`FIRMWARE_NAME "telelogger"`, `FIRMWARE_VERSION "5.1.0"`, `BLE_PROTOCOL_VERSION 2` (reported by `VER?`).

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
