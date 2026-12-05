# Protocol Detection Analysis

Scope: why the Freematics ONE+ Model B with `firmware_v5/telelogger` fails to establish diagnostic communication with a 2002 Volkswagen Golf Mk4, and how protocol detection was made reliable for both legacy and modern vehicles.

**Evidence levels used in this document**

| Level | Meaning |
|---|---|
| **[code]** | Read directly from the source code in this repository (file and line given). |
| **[calc]** | Derived from timing figures in the ISO standards and the code's constants. |
| **[vendor]** | Freematics' own sample code or documentation in this repository. |
| **[public]** | Public community or vendor sources (linked). Not verified here. |
| **[hypothesis]** | Plausible, but it cannot be confirmed without the device and the vehicle. |

**No Freematics device and no Golf Mk4 were available.** Nothing in this document claims the vehicle problem was reproduced or fixed on the car.

---

## 1. Original issue

- **Hardware and firmware:** Freematics ONE+ Model B running `firmware_v5` (telelogger), connected to the app over BLE.
- **Symptom:** it connects to some vehicles. On a 2002 VW Golf Mk4 no diagnostic communication is ever established.
- **What the app saw:** the BLE connection succeeded. `STAT?` kept reporting `OBD=0`, so the app showed "no communication with the vehicle". Neither the firmware nor the app could say *why*: there was no detection state, no failure reason and no log.

## 2. Communication path

```
Vehicle ECU ──K-Line (pin 7) / CAN (pins 6,14)──► OBD co-processor (STM32, closed firmware)
          ──UART 115200 (ESP32 GPIO13/14)──► ESP32: FreematicsPlus COBD + telelogger.ino
          ──BLE GATT ABF0 (FFE1 write / FFE2 notify)──► Flutter app (BleObdService → AppController)
```

| Layer | What it does | Can we change it? |
|---|---|---|
| Vehicle ECU | Answers on its own protocol and address | No |
| Transceivers and co-processor | Physical CAN/K-Line, 5-baud and fast init, ISO-TP, checksums, keep-alive. Driven by ELM327-style AT commands. | **No.** Its firmware is closed and not in this repository [code: only `CLink_UART`/`CLink_SPI` talk to it] |
| ESP32 firmware | Chooses the protocol (`ATSP`), sends requests, waits for replies, decides "connected" | **Yes** |
| BLE | Transport between firmware and app | Yes (both ends) |
| App | Displays state, sends commands | Yes |

Key consequence: the ESP32 has no direct access to the K-Line. `FreematicsPlus.h` defines no K-Line pins, and every OBD byte goes through `CLink_UART` to the co-processor [code: `FreematicsPlus.h:53–57`, `FreematicsPlus.cpp FreematicsESP32::begin`]. Bit-level K-Line timing (5-baud address byte, W1–W4, P1–P4, checksum) is therefore executed by the co-processor. The ESP32 controls only:
- which protocol is requested;
- how long it waits for a reply;
- when and how often it retries;
- how it validates the reply;
- what it reports.

## 3. Existing detection mechanism (before this change)

| Step | Code | Behaviour |
|---|---|---|
| Link start | `FreematicsESP32::begin()` | UART 115200. `ATI` → `devType` (co-processor version) |
| Session init | `COBD::init(PROTO_AUTO, quick)` `FreematicsOBD.cpp:354–430` | `ATZ` (×3, 1 s each), `ATE0`, `ATH0`. `ATSP n` only when the protocol is not AUTO. |
| Probe | same | `readPID(0x0D)`: send `010D`, `link->receive(…, OBD_TIMEOUT_SHORT = 1000 ms)`. Two probes, or one when `quick`. |
| Success test | `readPID()` | Any occurrence of `"41 0D"` |
| PID map | same | `0100…01E0` with a 30 s timeout each |
| Waiting | `CLink_UART::receive` | Waits for `"\r>"` or the timeout. If `"..."` appears (`SEARCHING...`, `BUS INIT: ...`), the buffer is cleared and the timeout extended by 30 s. |
| Boot | `telelogger.ino initialize()` | `obd.init()`, AUTO, 2 probes |
| Retry loop | `telelogger.ino process()` | While not connected: `obd.init(PROTO_AUTO, true)` every cycle (about every 1–2 s), each time starting with `ATZ`. No backoff, no explicit protocol, no recovery delay. |
| Lost ECU | `process()` | 3 errors → `obd.init()`. If that fails: "ECU OFF" and standby. |
| Report | `STAT?` | Only `OBD=0/1`. `PROTO?` answered `ERR:NO_OBD` until connected. |
| App | `BleObdService` | Cannot select a protocol (no AT protocol command is whitelisted). Shows only `OBD=0/1`. |

## 4. Root-cause evaluation (§3 of the spec)

| # | Candidate cause | Finding | Evidence | Verdict |
|---|---|---|---|---|
| 1 | Incorrect automatic detection | Detection relied entirely on the co-processor's internal auto search plus one PID probe. There was no explicit per-protocol fallback, and `ATSP 0` was never sent, so a protocol stored inside the co-processor (ELM327 `ATSP` saves its value) would never be left. | [code] `init()` sends `ATSP` only when not AUTO | **Confirmed design weakness** |
| 2 | Missing protocol support | J1850 is absent from `OBD_PROTOCOLS`. VAG KW1281 (`0x10`) is in the enum and in Freematics' own sample, but telelogger never used it. | [code] `OBD.h`; [vendor] `firmware_v5/simple_obd_test/simple_obd_test.ino:44` uses `obd.init(PROTO_VAG_KW1281, true)` | **Confirmed gap** for pre-EOBD VAG ECUs |
| 3 | Incomplete protocol implementation | K-Line protocols are implemented inside the closed co-processor and cannot be inspected. | [code] | Unverifiable here |
| 4 | Incorrect K-Line initialization | The co-processor performs it. The ESP32 gave up after 1 s (see #14). | [code] + [calc] | Timing on the ESP32 side is confirmed wrong; co-processor side unverifiable |
| 5 | Incorrect 5-baud init | The address byte 0x33 at 5 baud takes 10 bits × 200 ms = **2.0 s**. Add W1 (60–300 ms), W2/W3 (≤20 ms), W4 (25–50 ms) and the first P2/P3 request/response: **≈2.3–3.0 s before the first answer** can exist. The ESP32 waited 1.0 s. | [calc] ISO 9141-2 / ISO 14230-2 timing; `OBD_TIMEOUT_SHORT 1000` | **Confirmed defect** (unless the co-processor prints `...` within 1 s, which is undocumented) |
| 6 | Incorrect fast init | Fast init (25 ms low + 25 ms high + StartCommunication) fits in 1 s on its own. During an AUTO search, though, it comes after the CAN attempts and possibly 5-baud attempts. | [calc] | Possible contributor in AUTO mode |
| 7 | Incorrect baud rate | K-Line 10.4 kbaud is fixed inside the co-processor. The ESP32 ↔ co-processor UART is a correct 115200. | [code] | Not the cause on the ESP32 side |
| 8 | Incorrect timing | 1 s probe timeout. The retry probe was sent while the first K-Line init could still be running; ELM-style interfaces abort the current activity when a byte arrives. Each `process()` cycle restarted the co-processor (`ATZ`) without the W5 ≥ 300 ms idle time or a longer recovery. | [code] `process()`, `init()` | **Confirmed defect** |
| 9 | Incorrect ECU addressing | Generic OBD uses functional address 0x33 (K-Line) and 0x7DF (CAN), which is correct for OBD-II/EOBD. VW-specific engine diagnostics use address 0x01 (KW1281/VAG KWP), which was never used. | [code]; [public] | Correct for OBD; **gap** for VW-only ECUs |
| 10 | Incorrect headers | Not a cause of detection failure. However, earlier v2 code assumed ELM327 numbering (8 = CAN 11-bit 250k), while the Freematics enum defines `PROTO_ISO15765_29B_250K = 0x8` and `PROTO_ISO15765_11B_250K = 0x9`. UDS gating and the app's `isCan11` used the ELM meaning. | [code] `OBD.h:62–63`, `telelogger.ino bleUdsRequest`, `diagnostic_scan_service.dart` `isCan11` | **Confirmed inconsistency.** Fixed by deriving bit width from the `ATDP` text (see §9). |
| 11 | Unsupported manufacturer-specific communication | A 2002 Mk4 TDI (EDC15) predates EU diesel EOBD (from 2003/2004) and may answer only VW KW1281 at address 0x01. | [public] Ross-Tech MkIV page; KW1281 tool compatibility list | **Likely root cause for diesel variants** [hypothesis until tested] |
| 12 | Incorrect checksum handling | Checksums are checked inside the co-processor. Errors appear only as text (`DATA ERROR`, `<DATA ERROR`, `<RX ERROR`), which `checkErrorMessage()` lumped into a generic failure, so they were never reported. | [code] `checkErrorMessage()` | **Reporting gap.** Fixed. |
| 13 | Incorrect response parsing | After a receive timeout the late reply stayed in the UART RX buffer. The next `sendCommand()` returned at the first `"\r>"` it found, consuming the **stale** reply. All later commands were then off by one (e.g. `ATZ` "succeeds" on an old `41 0D` reply). | [code] `CLink_UART::receive()`: nothing drains late bytes | **Confirmed defect**, triggered precisely by the K-Line timeout above |
| 14 | Insufficient timeout | 1000 ms for the first request on a protocol that needs 2.3–3.0 s. | [code] + [calc] | **Confirmed defect** |
| 15 | Incorrect ECU wake-up | `ATZ` before each init, `leaveLowPowerMode()` after standby. K-Line keep-alive is handled by the co-processor. | [code] | Not identified as a cause |
| 16 | Incorrect retry behaviour | Probe retry without waiting. Full re-init every cycle. No backoff. | [code] | **Confirmed defect** |
| 17 | Premature failure | 2 × 1 s probes, then "failed". | [code] | **Confirmed defect** |
| 18 | Legacy vehicle handling | Every point above hits K-Line vehicles specifically. CAN vehicles answer `0100` in < 100 ms and were unaffected. | [calc] | **Confirmed.** This explains why "some vehicles work". |
| 19 | Firmware limitations | No protocol selection, persistence, progress or failure reason. | [code] | Confirmed. Fixed. |
| 20 | Library limitations | `COBD::init()` returned only `bool`, with a fixed timeout and no reason code. | [code] | Confirmed. Extended (backward compatible). |
| 21 | Hardware/transceiver limitations | ONE+ provides CAN (pins 6/14) and K-Line (pin 7) via the co-processor. No J1850 driver. No L-Line or second K-Line control. **On Mk4 cars the K-Line runs through the radio harness, and an aftermarket radio can interrupt it.** | [code] enum; [public] Mk4 forum reports | Physical check added to the test procedure |
| 22 | BLE issues | BLE was connected; BLE is not involved in ECU initialization. | [code] | Not the cause. It was the reporting channel that lacked information. |
| 23 | App-side protocol selection/initialization | The app never selects a protocol and could not cause the failure. However, it could not show detection progress or reasons, and offered no manual selection. | [code] | Not the cause; usability gap. Fixed. |

### 4.1 Conclusion: the responsible layer

1. **ESP32 firmware and library (confirmed by code and timing):**
   - The 1 s probe timeout is shorter than any 5-baud K-Line initialization.
   - Probes were retried immediately and the co-processor was reset every cycle.
   - Late replies left in the UART buffer desynchronized every following command.
   
   Together these make reliable K-Line detection on ISO 9141-2 and KWP2000 5-baud vehicles practically impossible, while CAN vehicles keep working. That matches the observed "works on some vehicles". This is the most probable cause for a **petrol** 2002 Golf, which uses EOBD over K-Line.
2. **Protocol support (likely, vehicle dependent):** a 2002 **diesel** Golf (TDI, EDC15) may not support generic OBD at all. It would then need VW KW1281 at address 0x01, which telelogger never attempted.
3. **Physical layer (possible, vehicle specific):** a K-Line interrupted by an aftermarket radio installation would block every protocol. No firmware change can fix that.

Which of these applies to the user's car can be decided only with the new detection log captured on the vehicle (§11). The firmware now records exactly what is needed: per-protocol result, error text, response time and battery voltage.

## 5. Golf Mk4 (2002) compatibility analysis

| Aspect | Analysis |
|---|---|
| Diagnostic bus on the OBD port | **K-Line (pin 7)**. CAN diagnostics on the OBD port arrived with later platforms (Mk5). A 2002 Mk4 must **not** be assumed to use CAN. [public: Ross-Tech MkIV] |
| Generic OBD (emissions) | 5-baud init to address **0x33**, 10.4 kbaud. The ECU's key bytes decide between **ISO 9141-2** (`08 08` / `94 94`) and **ISO 14230-4 KWP2000** (key byte 2 = `0x8F`). Some ECUs also accept KWP2000 **fast init**. The protocol cannot be predicted from the model: it depends on the engine ECU (Simos, Magneti Marelli, Bosch ME7.x, EDC15). |
| Market and fuel | **US:** OBD-II mandatory, so generic OBD is expected for all engines. **EU petrol:** EOBD mandatory for new registrations from 2001, so it is expected. **EU diesel:** EOBD from 2003/2004, so a 2002 TDI may have **no generic OBD**. [public] |
| VW-specific diagnostics | **KW1281** (VAG "KWP1281"): 5-baud init to address **0x01** (engine), key bytes `01 8A`, block protocol with byte-wise complement acknowledgement, 9600/10400 baud. Many Mk4 ECUs also offer **VW KWP2000** at the same addresses. These are manufacturer protocols, not OBD. |
| Addressing | Generic OBD: 0x33 (functional). VW: 0x01 engine, 0x03 ABS, 0x15 airbag, 0x17 cluster, and so on. Only engine/OBD access is in scope. Scanning other addresses is outside the spec's safety rules. |
| ONE+ feasibility | Generic OBD over K-Line: yes; the co-processor implements protocols 3/4/5. KW1281: the co-processor exposes `PROTO_VAG_KW1281` [vendor sample], but its behaviour (what `0100`/`010D` map to) is undocumented. Full VCDS-style diagnostics (measuring blocks, VW fault codes) would need either documented KW1281 primitives from the co-processor or direct K-Line access. The ESP32 has neither. |
| Extra requirements for full VW support | One of: (a) a co-processor firmware with a documented KW1281/VAG-KWP API (Freematics); or (b) an external K-Line transceiver (e.g. L9637D) wired to a free ESP32 UART on the expansion port, plus a KW1281/KWP2000 stack on the ESP32. Both are outside what can be done or verified here. |

## 6. Hardware limitations (ONE+ Model B)

1. No J1850 PWM/VPW physical layer. The protocols are absent from the co-processor API, so they are **not supported**.
2. K-Line and CAN are reachable only through the co-processor. Its timing parameters can be influenced only through AT commands it may or may not support (`ATKW0`, `ATST`, `ATAT`). Support is tested at run time (the `OK` versus `?` reply is logged).
3. The co-processor firmware is closed. Its auto-search order, `...` progress output, keyword checks and KW1281 behaviour cannot be inspected.
4. Protocol numbers 8/9 differ between the Freematics enum and ELM327. The firmware now uses the `ATDP` text to determine CAN bit width.
5. Only one K-Line (pin 7). No L-Line, no single-wire or medium-speed CAN on pins 1/3/11.

## 7. Firmware limitations (before the change)

- The probe timeout was fixed at 1 s.
- There was no failure reason, no per-protocol attempt and no persistence of the working protocol.
- The UART RX buffer was never flushed, so stale replies caused desynchronization.
- The auto search was retried every cycle with `ATZ`.
- Nothing was observable over BLE (state, progress, log).
- `PROTO?` was available only after success.

## 8. Application-side issues (before the change)

- No manual protocol selection and no connection tools: no retry, no detection restart, no cache clear.
- No detection progress, failure reason or log export.
- The vehicle-link state was derived only from `OBD=0/1`, so "detecting", "init failed", "no ECU response" and "interrupted" could not be told apart.
- The CAN 11-bit test used ELM numbering (`6`/`8`).

## 9. Proposed solution

1. **Library (`COBD::init`, extended, not replaced):**
   - optional per-call options: probe timeout, probe count, retry delay, `0100` probe, extra adapter commands;
   - structured result: a reason code, response time and a reply excerpt;
   - stale-input flush before every command sequence;
   - the default call stays byte-for-byte compatible.
2. **Firmware detection engine (telelogger):**
   - interface check and voltage reading;
   - try the cached protocol first, then the co-processor AUTO search with a long timeout;
   - then explicit protocols in order: CAN 11/500, 29/500, 11/250, 29/250, KWP fast, KWP 5-baud, ISO 9141-2, each with its own timeout and recovery delay;
   - a K-Line compatibility pass (`ATKW0`) only when a K-Line attempt showed evidence of an ECU;
   - validated `41 00` responses;
   - NVS persistence of the working protocol;
   - bounded rounds with backoff;
   - session recovery on the known protocol.
3. **BLE:** additive commands for detection status, supported protocols, paged detection log, manual selection, cache clear, retry, restart and session reset. `STAT?`, `CAP?` and `PROTO?` are extended with new fields only.
4. **App:**
   - connection phase model (Bluetooth versus interface versus detection versus ECU);
   - connection tools card with a manual selector, progress, errors and actions;
   - detection log viewer and export;
   - per-vehicle protocol memory (hint).
5. **VW KW1281:** experimental manual option only, never part of automatic detection. Clearly labelled as needing hardware verification.

## 10. Implemented solution

Details and before/after code: `FIRMWARE_MODIFICATIONS.md` Part 2 (§28–§53). Requirement tracking: `IMPLEMENTATION_PROGRESS.md`.

### 10.1 Library (`FreematicsPlus`)

- `COBD::init(protocol, quick, opts)`: optional per-call timing, a validated `0100` probe, adapter AT commands (`AT…` only), a retry mask, and a result report (`lastInit`: reason, probes, response time, reply excerpt). Without `opts` it behaves as before.
- Stale input is flushed before every command (`CLink::flushInput`), which fixes the off-by-one desynchronisation (§4 #13).
- `COBD::detectProtocol()`: one bounded round over an ordered candidate list, with recovery delays and a K-Line compatibility pass (`ATKW0`, `ATST FF`) when a K-Line ECU showed signs of life.
- `utility/obd_detect.h`: protocol table with per-protocol timing (CAN 1.5 s, KWP fast 3 s, 5-baud 6 s, automatic 12 s), reply classification into 13 reasons, response validation, and `ATDP` parsing.
- `CLink_UART::receive()`: an idle callback keeps BLE answered during long waits, and discarded progress text is remembered (`BUS INIT: …`).

### 10.2 Firmware (`telelogger.ino` 5.2.0)

- Detection engine (`detRun`/`detDue`):
  - boot round: cached protocol, or the 5.1.0 automatic search;
  - short rounds every 5 s;
  - full rounds at the first retry and then with back-off (60 → 300 s);
  - an immediate round when the engine starts (voltage rise);
  - session recovery: same protocol, then the automatic search with `ATSP 0`.
- NVS persistence of the working protocol (`OBD_PLAST`) and the manual selection (`OBD_PSEL`).
- BLE: `DET?`, `PROTOS?`, `DETLOG?` (24-entry log with all §11 fields), `DETECT`, `DETECT FULL`, `OBDRESET`, `PROTO=`, `PROTOCLR`, `PHINT=`. `STAT?`/`PROTO?`/`CAP?` gained fields only.
- CAN identifier length and the cached protocol are derived from the `ATDP` text (fixes §4 #10 and the UDS gate).
- VW KW1281: experimental manual option, never automatic.

### 10.3 App

- `lib/models/protocol_detection.dart`: parsers and a connection-phase model with 10 phases. Bluetooth alone is never "vehicle connected".
- `BleObdService`: detection status, catalog and log, plus polling while detection runs or is shown.
- `AppController`: tools (retry, full detection, reset session, clear stored protocol, manual selection), per-vehicle protocol memory with a hint to the device, and the export report.
- `VehicleConnectionCard` (Device management): phase steps, progress (protocol and init being tried), the detected protocol, the failure reason with advice, the manual selector (only supported protocols, with a warning for experimental ones), tool buttons, the supported-protocol list, and log export (copy / PDF).
- The vehicle overview and the scanner show the connection phase. `diagnostic_scan_service` uses the corrected CAN bus derivation.

### 10.4 Supporting technical evidence

All evidence is from software. **No hardware or vehicle measurement exists.**

| Claim | Evidence |
|---|---|
| A 1 s probe cannot detect a 5-baud K-Line ECU; 6 s can | Library tests `legacy_init_fails_on_5baud_kline_without_progress_text` and `new_init_connects_5baud_kline_without_progress_text`. The simulated ECU answers 2.6 s after the init request, per the ISO 9141-2 timing in §4 #5. |
| Stale replies desynchronised the link; flushing fixes it | `stale_reply_is_flushed_before_next_init`, `readpid_ignores_late_reply_of_previous_request` |
| An ISO 9141-2 car missed by the co-processor's automatic search is found | `detect_golf_like_iso9141_when_auto_search_skips_kline` (library); `golf_like_kline_car_found_by_first_full_round` (engine: found in the first full round, 5 s after boot) |
| Non-standard key bytes are handled by a compatibility pass | `detect_kline_compat_pass_for_nonstandard_keywords` |
| CAN vehicles that worked are unaffected | `legacy_init_unchanged_for_can_vehicle`; `boot_round_on_can_vehicle_connects_and_remembers_protocol` (695 ms, one attempt) |
| Detection is bounded and does not flood the ECU | `schedule_short_rounds_and_full_round_backoff`: an ignition-off full round lasts 59.7 s; back-off 60/120/240/300 s |
| BLE stays responsive during K-Line detection | Engine test: 926 BLE service calls, longest gap 70 ms in a Golf-like round |
| Recovery after session loss | `recovery_same_protocol_then_automatic_search`, `recovery_fails_when_ignition_off` (9.8 s), `recovery_with_manual_selection_keeps_it` |
| Bluetooth is never shown as vehicle connection | App tests `Bluetooth alone is never a vehicle connection`, `Bluetooth connected is not vehicle connected` |
| The firmware builds | PlatformIO `espressif32@5.2.0`: SUCCESS, RAM 53,720 B, Flash 1,524,429 B |

Totals: library 33 tests / 191 checks; engine 20 tests / 246 checks; Flutter 464 tests; 0 failures (`TEST_REPORT.md` Part 2).

### 10.5 How to identify the Golf's actual cause with 5.2.0

Ignition on, then in the app: Device management → "Full detection", then "Export detection log". Read the log as follows:

| Log pattern | Meaning |
|---|---|
| A K-Line protocol `RES=OK` and round `RES=OK` | Generic OBD works. This was the ESP32 timing/desync defect, now fixed. Record which protocol it was. |
| K-Line attempts `BUS_INIT` / `DATA_ERROR`, `KCOMPAT` attempts too | An ECU is present but rejects the generic init. Likely a diesel without EOBD → try `PROTO=10` (KW1281, experimental). |
| All K-Line attempts `TIMEOUT`, no `BUS_INIT` | Nothing on pin 7 (radio harness or wiring), or the ignition is off. Check `V=` and the wiring. |
| `KCOMPAT` attempts with `X=0/3` | The co-processor does not accept `ATKW0`/`ATST`. Note it for Freematics support. |

## 11. Remaining limitations

See §6, `PROTOCOL_COMPATIBILITY_MATRIX.md` and `FIRMWARE_MODIFICATIONS.md` §46. In particular:
- **No protocol has been verified on hardware. The Golf Mk4 issue is not confirmed fixed.**
- KW1281 behaviour inside the co-processor is unknown. Full VW diagnostics would need co-processor support or extra K-Line hardware plus a protocol stack.
- The vehicle-specific root cause (petrol K-Line timing, diesel without EOBD, or a broken K-Line wire) must be confirmed with the detection log on the actual car (§10.5).
- A full round on a silent K-Line vehicle takes about 60 s. The log is kept in RAM only (24 entries).
- No J1850 transceiver.

## Sources

- [Ross-Tech: Volkswagen MkIV (Golf/Jetta/New Beetle)](https://ross-tech.com/vag-com/cars/vwmkIV.html)
- [Ross-Tech: OBD-II tour](https://ross-tech.com/vag-com/tour/obd-2.html)
- [kw1281test: known working VW/Audi platforms (Mk4 Golf/Jetta listed)](https://github-wiki-see.page/m/gmenounos/kw1281test/wiki/Known-working-VW-Audi-platforms)
- [TheSamba forum: 2002 Mk4 with no scanner communication (K-Line wiring)](https://www.thesamba.com/vw/forum/viewtopic.php?p=10218088)
- [Keyword Protocol 2000 overview](https://www.wikipedia.com/wiki/KWP2000)
