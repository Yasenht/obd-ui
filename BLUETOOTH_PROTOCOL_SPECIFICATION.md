# Bluetooth Protocol Specification — App ⇄ Freematics ONE+ (firmware_v5/telelogger)

| Item | Value |
|---|---|
| Protocol version | **2** (`BLE_PROTOCOL_VERSION` in `telelogger.ino`) — fully backward compatible with **v1** |
| Firmware | `telelogger 5.2.0` (`FIRMWARE_NAME`/`FIRMWARE_VERSION` in `telelogger.ino`). 5.2.0 keeps protocol v2 and only **adds** commands and reply fields (vehicle protocol detection, §8.7). |
| App implementation | `lib/ble_obd_service.dart` (transport, queue, framing, tags, handshake, detection polling), `lib/models/protocol_detection.dart` (DET?/PROTOS?/DETLOG? parsing, connection phases), `lib/services/diagnostic_scan_service.dart` (OBD/UDS usage), `lib/obd_frames.dart` (frame decoding) |
| Firmware implementation | `processBLE()` / `bleHandleCommand()` in `Freematics-master/firmware_v5/telelogger/telelogger.ino`, `ble_send_response()` in `Freematics-master/libraries/FreematicsPlus/utility/ble_spp_server.c` |
| Hardware validation | **Not performed** (no device/vehicle available in the development environment). Compile-verified only. |

---

## 1. Transport

| Property | Value |
|---|---|
| Technology | **Bluetooth Low Energy (GATT)** — not Bluetooth Classic SPP |
| Advertised name | `FreematicsPlus` |
| Service UUID | `0xABF0` (`0000abf0-0000-1000-8000-00805f9b34fb`) |
| Command characteristic | `0xFFE1` — Write / Write Without Response. **Max 20 bytes per write** (`SPP_CMD_MAX_LEN`). |
| Response characteristic | `0xFFE2` — Notify. Client must enable notifications (CCCD). |
| MTU | App requests 247 on Android; iOS negotiates automatically. Firmware resets its MTU to 23 on disconnect. |
| Encoding | ASCII |

## 2. Framing

### 2.1 Requests
`<command>\r` — a single write of at most 20 bytes **including** the `\r` and any tag.

### 2.2 Responses
* Every response is **exactly one frame terminated by a single `\r`**.
* v2 multi-line payloads (raw ELM327 replies from `OBD`/`OBDH`/`UDS`) use **`\n`** as the internal line separator; the `>` prompt and non-printable bytes are removed; leading/trailing blanks are trimmed. Therefore a frame never contains `\r` before its end.
* v2: a response longer than `MTU − 3` bytes (minimum 20) is split by the firmware into consecutive notifications, 10 ms apart (`ble_send_response()`). v1 sent one notification and the BLE stack **silently truncated** anything longer than `MTU − 3`.
* The app concatenates notifications and completes a response when `\r` arrives. A response without `\r` before the timeout is reported as `invalidResponse` (it is never treated as a success).
* Maximum response size: 400 bytes (`BLE_RESP_MAX`, reported by `CAP?` as `MAXRESP`).

### 2.3 Echo
`ATE1` makes the firmware prefix each response with `<command>\r`. The app always sends `ATE0` during the handshake and ignores a frame equal to the command text.

### 2.4 Request tags (v2)
* Request: `#<tag>:<command>\r` where `<tag>` is 1–6 alphanumeric characters.
* Response: `#<tag>:<payload>\r`.
* Untagged requests receive untagged responses (v1 behaviour).
* The app enables tags only when `CAP?` reports `TAGS=1`. The app uses one-character tags (`0-9A-Za-z`, in rotation), so a five-PID batch with its tag is exactly 20 bytes. If a tag would still make the write exceed 20 bytes, the request is sent untagged; after such a request times out the app waits 600 ms before the next one.
* The app discards any frame whose tag does not match the in-flight request (late reply to a timed-out request), including a tagged frame that arrives while an untagged request is in flight, and counts it in `stats.staleDiscarded`.

## 3. Command queue & concurrency (app side)

* One command in flight at a time; additional commands wait in a priority queue: `high` (handshake / user) → `normal` (diagnostics) → `low` (live polling, `STAT?`).
* Limits: 24 queued commands total, 6 `low` commands; beyond that the request fails immediately with `ObdErrorKind.busy` (prevents request accumulation).
* Live polling is skipped while a comprehensive scan runs, so diagnostic scans and live data never interleave on the bus.
* `STAT?` keep-alive polling (every 20 s) runs only when the queue is empty.

## 4. Firmware-side scheduling (v2)

`processBLE()` is called both from the main loop (safe) and from `OBD::idleTasks()` **while an OBD request to the co-processor is in flight** (unsafe). In v1 the `01xx` command could start a second OBD transaction inside the first one, corrupting the UART exchange.

v2 rule: commands that need the OBD link (`OBD`, `OBDH`, `UDS`, `PROTO?`, and `01xx` when no fresh cached value exists) received in the unsafe context are **deferred** into a single slot and answered at the next safe `processBLE()` call (normally within one main-loop cycle, ≤ 1 s while driving, ≤ 5 s when stationary). If the slot is occupied the new command is answered `ERR:BUSY`. Commands that do not touch the OBD link are answered immediately.

On BLE disconnect the firmware drops queued commands of the previous connection.

**5.2.0: BLE during protocol detection.** A detection round can wait several seconds per K-Line attempt, and a full round on a silent vehicle takes about 60 s. While the co-processor link waits, it calls `detLinkIdle()` about every 50 ms, which runs `processBLE(0, false)` (the unsafe context above). Status commands (`DET?`, `STAT?`, `DETLOG?`, `PROTOS?`, `VER?`, `CAP?`, `PROTO=`, …) are therefore answered during a round. Commands that need the OBD link are deferred until the round ends. In simulation, the longest gap between BLE checks during a K-Line round was 70 ms (`firmware_tests/engine_tests.cpp`, `golf_like_kline_car_found_by_first_full_round`). Before 5.2.0, BLE was not processed during `initialize()`.

## 5. Handshake (app)

| Step | Command | Timeout | Notes |
|---|---|---|---|
| 1 | `ATE0` | 4 s | disable echo |
| 2 | `ON` | 4 s | leave standby (existing v1 command) |
| 3 | `VER?` | 4 s | `ERROR`/no parse → **v1 legacy mode** (tags off, limited features) |
| 4 | `CAP?` | 4 s | v2 only; enables tags if `TAGS=1` |
| 5 | `STAT?` | 4 s | v2 only; sets vehicle-link state |
| 6 | `PROTOS?` | 4 s | only when `CAP?` `CMDS` contains `DET?` (5.2.0+); protocol list for manual selection |
| 7 | `DET?` | 4 s | same condition; detection state. While `DET=RUNNING`, or while a screen shows it, the app polls `DET?` every 2 s, only when the command queue is empty |

## 6. Error responses

| Response | Version | Meaning | App `ObdErrorKind` |
|---|---|---|---|
| `ERROR` | v1/v2 | Unknown command | `unsupportedCommand` |
| `N/A` | v1/v2 | Value not available / PID unsupported | `unsupportedPid` |
| `ERR:FORMAT` | v2 | Malformed arguments | `invalidResponse` |
| `ERR:DENIED` | v2 | Service/mode not on the read-only whitelist | `safetyBlocked` |
| `ERR:NO_OBD` | v2 | Device is not communicating with the vehicle (ignition off, ECU asleep, standby) | `obdConnection` |
| `ERR:TIMEOUT` | v2 | No reply from the co-processor/ECU within the firmware timeout | `ecuCommunication` |
| `ERR:EMPTY` | v2 | Reply contained no printable data | `invalidResponse` |
| `ERR:BUSY` | v2 | Deferred slot occupied | `busy` (app retries once after 600 ms) |
| `ERR:PROTOCOL` | v2 | UDS requested on a non 11-bit CAN vehicle | `unsupportedCommand` |
| `ERR:MOVING` | v2 | `DTCCLR` refused because the last fresh speed reading was > 0 (5.4.0: speed read just before clearing) | `safetyBlocked` |
| `ERR:REFUSED` | 5.4.0 | `DTCCLR`: a control unit answered `7F 04 xx`, often because the engine is running | `deviceCommunication` (the app explains it) |
| `ERR:STANDBY` | 5.2.0 | `DETECT` / `OBDRESET` refused: the device is in standby (ignition off). Send `ON` first. | `unsupportedCommand` (shown with the firmware text) |
| `ERR:UNSUPPORTED` | 5.2.0 | `PROTO=` / `PHINT=` with a protocol the firmware cannot use (e.g. J1850 `1`/`2`) | `unsupportedCommand` |
| `ERR:NVS` | 5.2.0 | `PROTOCLR` could not erase the stored values (flash error) | `unsupportedCommand` |
| `OK:CONNECTED`, `OK:RUNNING`, `OK:VOLATILE` | 5.2.0 | Success variants: already connected / round already running / selection applied but not saved to flash | success |
| `NO DATA`, `UNABLE TO CONNECT`, `CAN ERROR`, `BUS ERROR`, `?` | passthrough | Raw ELM327 status from the co-processor | `unsupportedPid` / `ecuCommunication` |

Classification is implemented in `ObdResponseClassifier.classify()` (`lib/obd_protocol.dart`).

---

## 7. Existing commands (v1) — preserved

All v1 commands keep their v1 request and response format. Behavioural changes in v2 are listed in the last column.

| Command | Response | Description | v2 change |
|---|---|---|---|
| `UPTIME` / `TICK` | `<ms>` | Milliseconds since boot | — |
| `BATT` | `<volts>` e.g. `12.61` | Battery voltage measured by the **device ADC** (not ECU PID 0142) | — |
| `RESET` | (no reply; device restarts) | Restart the ESP32 | — |
| `OFF` / `ON` | `OK` | Enter / leave standby | — |
| `ON?` | `0`/`1` | 1 = working (not standby) | — |
| `APN?`, `APN=<apn>` | value / `OK`/`ERR` | Cellular APN (NVS) | — |
| `NET_OP`, `NET_IP`, `NET_PACKET`, `NET_DATA`, `NET_RATE`, `RSSI` | value | Telemetry network status | — |
| `SSID?`, `SSID=`, `WPWD?`, `WPWD=` | value / `OK` | Wi-Fi settings (NVS) | 5.4.0: `WPWD?` returns `SET` or `-`. The settings have no effect unless the firmware is built with `ENABLE_TELEMETRY 1`. |
| `TEMP`, `ACC`, `GYRO`, `GF` | value | MEMS (when present) | — |
| `ATE0` / `ATE1` | `OK` | Echo off / on | — |
| `FS` | `<bytes>` | Log file size | — |
| `01<PID>` | firmware-normalised **decimal** value or `N/A` | Mode 01 PID | **Fixed:** v1 returned a cached `0` for PIDs that had never been read (e.g. unsupported PIDs) and could nest an OBD transaction. v2 uses the cache only if read within 15 s, otherwise reads live (deferred when unsafe) and returns `N/A` when unsupported or the OBD link is down. |
| `VIN` | 17-char VIN or `N/A` | VIN cached at OBD init | — |
| `LAT`, `LNG`, `ALT`, `SAT`, `SPD`, `CRS` | value | GNSS (only when a fix object exists) | — |
| `03` | `43 <count> <hi lo>…` | Cached DTCs (max 6, one ECU) and requests a background refresh | — (kept for compatibility; v2 apps use `OBDH 03`) |
| `DTCS?` | same as `03` | Cached DTCs, no refresh | — |
| `02` | `42 <count> <hi lo>…` | **Legacy:** a copy of the cached Mode 03 DTC list with mode byte `42`. **This is not freeze-frame data.** | Unchanged for backward compatibility; documented as deprecated. v2 apps use `OBD 020200`/`OBD 02xx00`. |
| `DTC?` | `DTC=<n>` | Cached DTC count | — |
| `DTCS>` | `REQ` | Request a background DTC refresh | — |
| `DTCCLR` | `OK` | Request DTC clear (Mode 04) — executed in the main loop when OBD is ready | **Safety guard:** `ERR:MOVING` when the last fresh speed reading is > 0. App also requires explicit user confirmation. **5.4.0:** clears at once and replies after the car has answered (up to about 10 s): `OK`, `ERR:MOVING`, `ERR:REFUSED`, `ERR:NO_OBD` (no session, or the speed cannot be read), or `ERR:TIMEOUT` (sent, no clear answer: read the codes). |

## 8. New commands (v2)

### 8.1 `VER?` — firmware identity
* Response: `FW=<name> <version>;BLEP=<protocol>;BUILD=<__DATE__>`
* Example: `VER?` → `FW=telelogger 5.2.0;BLEP=2;BUILD=Dec  2 2026` (5.1.0 answers the same format).

### 8.2 `CAP?` — capability discovery
* Response: `;`-separated `KEY=VALUE` list.

| Key | Meaning |
|---|---|
| `BLEP` | Protocol version |
| `OBD`, `GNSS`, `MEMS`, `STORAGE`, `WIFI` | Compile-time features (1/0) |
| `DEV` | Device type reported by the co-processor (`sys.devType`) |
| `MTU` | Current negotiated MTU |
| `TAGS` | 1 = request tags supported |
| `CMDS` | v2 commands: `VER?,CAP?,STAT?,PROTO?,OBD,OBDH,UDS`. 5.2.0 appends `DET?,PROTOS?,DETLOG?,DETECT,OBDRESET,PROTO=,PROTOCLR,PHINT=`. The app enables the detection tools only when `DET?` is listed. |
| `OBDMODES` | Passthrough whitelist: `01,02,03,05,06,07,09,0A` |
| `UDS` | UDS whitelist: `1901,1902,22` |
| `MAXRESP` | Max response bytes (400) |

Example: `BLEP=2;OBD=1;GNSS=1;MEMS=1;STORAGE=1;WIFI=1;DEV=14;MTU=247;TAGS=1;CMDS=VER?,CAP?,STAT?,PROTO?,OBD,OBDH,UDS;OBDMODES=01,02,03,05,06,07,09,0A;UDS=1901,1902,22;MAXRESP=400`

### 8.3 `STAT?` — runtime state (distinguishes Bluetooth link from vehicle link)
* Response: `OBD=<0|1>;STBY=<0|1>;WORK=<0|1>;GPS=<0|1>;MEMS=<0|1>;STOR=<0|1>;V=<volts>;UP=<ms>;OBDERR=<n>;OBDTO=<n>;VIN=<0|1>`
* `OBD=1` means the co-processor completed OBD initialisation with the vehicle. `V` is the device-measured voltage (ATRV/ADC).
* App mapping: `STBY=1` → `VehicleLinkState.standby`; `OBD=1` → `active`; `OBD=0` → `noResponse`.
* 5.2.0 appends `;DET=<IDLE|RUNNING|OK|FAILED|ABORTED>;PROTO=<hex>`: the detection state and the protocol of the current session (`FF` = none). Example: `OBD=0;STBY=0;WORK=1;GPS=0;MEMS=1;STOR=1;V=12.40;UP=5000;OBDERR=0;OBDTO=0;VIN=0;DET=RUNNING;PROTO=FF`. The app starts `DET?` polling when it sees `DET=RUNNING`. Older apps ignore the extra fields.
* 5.4.0 appends `;RST=<n>`: the reason for the last restart (`esp_reset_reason()`; 6 = task watchdog).

### 8.4 `PROTO?` — negotiated vehicle protocol
* Executes `ATDPN` and `ATDP` on the co-processor (needs the OBD link; deferred when unsafe).
* Response: `DPN=<code>;DP=<description>` e.g. `DPN=A6;DP=AUTO, ISO 15765-4 (CAN 11/500)`; unknown parts are `?`.
* 5.2.0 appends `;SEL=<AUTO|hex>;CACHED=<hex|->;BUS=<CAN|K|?>;BITS=<11|29|0>`: the manual selection, the last working protocol stored in the device, the bus type and the CAN identifier length. Example: `DPN=A6;DP=AUTO, ISO 15765-4 (CAN 11/500);SEL=AUTO;CACHED=6;BUS=CAN;BITS=11`.
* App (`sessionBusFromProtoFields`): uses `BUS`/`BITS` when present, then the `DP` text (`CAN 11/…` or `CAN 29/…`, `9141`, `14230`), and only then the `DPN` number. From the number it takes only that 6–9 is CAN and that 6 is 11-bit. **Fixed in 5.2.0:** the 5.1.0 app treated `DPN` 8 as 11-bit. That is ELM327 numbering; in the Freematics enum 8 is CAN 29-bit 250k and 9 is CAN 11-bit 250k.
* Errors: `ERR:NO_OBD`, `ERR:TIMEOUT`.
* Note: support for `ATDP`/`ATDPN` by the Freematics co-processor firmware has **not been hardware-verified**; the app treats `?` as "protocol unknown".

### 8.5 `OBD <hex>` / `OBDH <hex>` — read-only OBD-II passthrough
* `<hex>`: 2–12 hex digits, even length. First byte = OBD service.
* **Whitelist:** `01` (live data), `02` (freeze frame), `03` (stored DTC), `05` (O2 tests, non-CAN), `06` (on-board monitor results), `07` (pending DTC), `09` (vehicle info), `0A` (permanent DTC). **Mode 04 (clear) and 08 (control/actuator tests) are refused with `ERR:DENIED`.**
* `OBDH` temporarily enables headers (`ATH1`) so each line identifies the responding ECU, then restores `ATH0` (always, also on failure).
* Firmware timeouts: 3000 ms (5000 ms for `03`/`07`/`0A`); the co-processor extends the wait while it prints `SEARCHING...`.
* Response: the co-processor's ELM327-style reply, sanitised (lines joined with `\n`, no `>`).
* App timeouts: 10 s (14 s for DTC modes) to cover deferral.

Examples (illustrative formats, not captured from a real vehicle):
```
OBDH 0100  → 7E8 06 41 00 BE 3F A8 13\n7E9 06 41 00 98 18 80 01
OBDH 03    → 7E8 04 43 01 03 01\n7E9 02 43 00
OBD 0902   → 014\n0: 49 02 01 31 47 31\n1: 4A 43 35 34 34 34 52\n2: 37 32 35 32 33 36 37
OBD 020200 → 42 02 00 03 01
OBD 010C0D → 41 0C 0B B8 0D 32        (multi-PID request, CAN only)
OBD 04     → ERR:DENIED
```
Headered formats decoded by the app (`ObdFrameParser`): CAN 11-bit (`7E8 …`, ISO-TP single/first/consecutive frames reassembled per ECU), CAN 29-bit (`18 DA F1 10 …`), K-Line/J1850 (3 header bytes + checksum).

### 8.6 `UDS <hdr> <hex>` — experimental read-only UDS (ISO 14229)
* Format: `UDS 7E0 1902FF` — exactly one space after `UDS` and after the header; 6 hex digits of request.
* `<hdr>`: **only `7E0`…`7E7`** (standard OBD physical request IDs). No address scanning.
* Allowed services: `19 01` (number of DTCs by status mask), `19 02` (DTCs by status mask), `22 xx xx` (read data by identifier). Everything else → `ERR:DENIED`. No session control, no security access, no writes.
* Requires an 11-bit CAN protocol, otherwise `ERR:PROTOCOL`. 5.2.0 takes this from the `ATDP` text (`CAN 11/…`), then from the detected bit width, and only then from `ATDPN` ending in `6`. 5.1.0 also accepted `8`, which is CAN 29-bit 250k in the Freematics enum.
* Sequence on the co-processor: `ATDP` (and `ATDPN` if needed) → `ATSH <hdr>` → request → `ATSH 7DF` (restore functional header).
* Response: raw reply (e.g. `59 02 FF 03 01 00 2F` or negative `7F 19 11`).
* The app only sends UDS when the user explicitly enables the "enhanced scan (experimental)" option, and only to ECUs that already answered OBD requests.

### 8.7 Vehicle protocol detection (firmware 5.2.0)

These eight commands report and control the firmware's protocol detection engine (`detRun()` in `telelogger.ino`; see `FIRMWARE_MODIFICATIONS.md` Part 2).

**Common rules for all of them:**
- None of them talks to the vehicle. They read state or queue a request that the main loop carries out, so they are answered at once, even during a detection round (§4).
- All fit the 20-byte write limit with a tag, e.g. `#zz:DETLOG? 1234\r` is 17 bytes.
- Protocol ids are hexadecimal values of the Freematics `OBD_PROTOCOLS` enum (table below), **not** ELM327 numbers.
- A firmware older than 5.2.0 answers `ERROR`. The app checks `CAP?` and never sends these commands to older firmware.

**Protocol ids**

| Id | Code (`PROTOS?`, logs) | Protocol | Bus | Init | Flags |
|---|---|---|---|---|---|
| `0` | `AUTO` | Co-processor automatic search (`ATSP 0`) | — | AUTO | M |
| `6` | `CAN11_500` | ISO 15765-4 CAN 11-bit 500 kbps | CAN | CAN | AM |
| `7` | `CAN29_500` | ISO 15765-4 CAN 29-bit 500 kbps | CAN | CAN | AM |
| `9` | `CAN11_250` | ISO 15765-4 CAN 11-bit 250 kbps | CAN | CAN | AM |
| `8` | `CAN29_250` | ISO 15765-4 CAN 29-bit 250 kbps | CAN | CAN | AM |
| `5` | `KWP_FAST` | ISO 14230-4 KWP2000 fast init | K | FAST | AM |
| `4` | `KWP_5BAUD` | ISO 14230-4 KWP2000 5-baud init | K | 5BAUD | AM |
| `3` | `ISO9141` | ISO 9141-2 | K | 5BAUD | AM |
| `10` | `KW1281` | VAG KW1281 (experimental) | K | 5BAUD@01 | MX |

Flags: `A` = part of automatic detection; `M` = may be selected manually; `X` = experimental (never automatic, never cached). J1850 PWM/VPW are not supported by the hardware and are reported as `NOTSUP`.

**Result names** (`ARES`, `LAST`, `RES`)

| Name | Meaning | App label |
|---|---|---|
| `OK` | Valid `41 00` (or `41 0D` for KW1281) reply received | نجحت |
| `NO_LINK` | No co-processor link object | لا رابط مع المعالج المساعد |
| `NO_ADAPTER` | The co-processor did not answer `ATZ` | المعالج المساعد OBD لا يستجيب |
| `PROTO_REJECTED` | `ATSP n` was not accepted | البروتوكول غير مقبول في المعالج المساعد |
| `TIMEOUT` | No complete reply within the probe timeout | انتهت المهلة دون رد من ECU |
| `NO_DATA` | `NO DATA` | لا بيانات |
| `UNABLE` | `UNABLE TO CONNECT` | تعذر الاتصال |
| `BUS_INIT` | `BUS INIT: ...ERROR` (K-Line init failed) | فشلت تهيئة ناقل K-Line |
| `BUS_ERROR` | `CAN ERROR`, `BUS ERROR`, `BUS BUSY`, `FB ERROR`, other `ERROR` | خطأ في الناقل |
| `DATA_ERROR` | `DATA ERROR`, `<DATA ERROR`, `<RX ERROR` (checksum or format) | خطأ بيانات / مجموع تحقق |
| `INVALID` | A reply arrived but it is not a valid positive response | رد غير صالح أو ناقص |
| `STOPPED` | `STOPPED` | أُوقفت العملية |
| `REJECTED_CMD` | `?` | أمر غير مقبول |

**Round modes** (`MODE`, `M`)

| Mode | Started by | Attempts |
|---|---|---|
| `BOOT` | Device start / wake-up | Last working protocol, else the automatic search |
| `SHORT` | Retry every 5 s while no ECU answers | Same as BOOT |
| `FULL` | First retry after boot, then with back-off (60, 120, 240, then every 300 s) | Cached protocol (or the app's hint) → automatic search → CAN 11/500, 29/500, 11/250, 29/250 → KWP fast → KWP 5-baud → ISO 9141-2 → K-Line compatibility pass (only if a K-Line ECU showed signs of life) |
| `MANUAL` | Retry while a protocol is selected manually | Only that protocol |
| `RECOVER` | 3 read errors on a working session | Same protocol, then the automatic search (or only the manual selection) |
| `USER` | `DETECT`, `OBDRESET`, `PROTO=` | Like SHORT (or only the manual selection); the K-Line compatibility pass is added when a K-Line attempt showed signs of an ECU |
| `USER_FULL` | `DETECT FULL` | Like FULL |
| `IGNITION` | Battery voltage rose to ≥ 13.2 V (+0.8 V): engine started | Cached protocol, or a full round if none is known |

**Passes** (`PASS`, `PS`): `CACHED` (last working protocol), `AUTO` (automatic search with `ATSP 0`), `STD` (explicit protocol), `KCOMPAT` (K-Line retry with `ATKW0` and `ATST FF`), `MANUAL`, `RECOVER`.

#### `DET?` — detection state and progress
- **Request:** `DET?`. No parameters.
- **Response:** one line of `KEY=VALUE` fields:

| Field | Meaning |
|---|---|
| `DET` | `IDLE`, `RUNNING`, `OK`, `FAILED`, `ABORTED` |
| `MODE` | Mode of the current or last round |
| `ROUND` | Round counter since boot |
| `STEP`, `STEPS` | Attempt `STEP` of `STEPS` (STEP is 0 when not running) |
| `TRY`, `PASS` | Protocol and pass being tried (`-` when not running) |
| `T` | ms since the round started (0 when not running) |
| `ARES` | Result of the previous attempt in this round (`-` if none) |
| `ECU` | 1 = session established (a valid `0100` reply was received) |
| `ACTIVE`, `AUTO` | Protocol of the session (`-` if none); 1 = found by the automatic search |
| `BITS` | CAN identifier length of the session (11/29), 0 otherwise |
| `SEL` | Manual selection (`AUTO` = automatic detection) |
| `CACHED` | Last working protocol stored in NVS (`-` if none) |
| `HINT` | Protocol suggested by the app with `PHINT=` (`-` if none) |
| `LAST`, `LASTMS` | Result and duration of the last finished round |
| `FAILS` | Consecutive failed rounds |
| `NEXT` | ms until the next automatic round; `-1` = none planned (connected or standby); `0` = due now |
| `PID00` | Bitmap of the ECU's `0100` answer (PIDs 01–20), `-` when not connected |
| `V` | Battery voltage (device measurement) |
| `DESC` | `ATDP` text of the session (`-` if none) |

- **Example (connected):** `DET=OK;MODE=BOOT;ROUND=1;STEP=0;STEPS=1;TRY=-;PASS=-;T=0;ARES=OK;ECU=1;ACTIVE=6;AUTO=1;BITS=11;SEL=AUTO;CACHED=6;HINT=-;LAST=OK;LASTMS=695;FAILS=0;NEXT=-1;PID00=BE1FB810;V=12.4;DESC=AUTO ISO 15765-4 (CAN 11/500)`
- **Example (running):** `DET=RUNNING;MODE=FULL;ROUND=2;STEP=7;STEPS=8;TRY=4;PASS=STD;T=21540;ARES=TIMEOUT;ECU=0;ACTIVE=-;…`
- **Errors:** none (only `ERROR` from firmware older than 5.2.0).
- **App:** 4 s timeout, low priority; polled every 2 s while a round runs or the connection card is visible, and only when the queue is empty. The app shows the vehicle as connected only when `ECU=1` (and, for full confirmation, a valid OBD reply).
- **Compatibility:** read-only, no side effects.

#### `PROTOS?` — protocols the firmware can use
- **Request:** `PROTOS?`.
- **Response:** `PROTOS=<item>,<item>,…;NOTSUP=J1850_PWM,J1850_VPW`, where each item is `<id>:<code>:<bus>:<baud>:<init>:<flags>` (table above). About 280 bytes.
- **Example:** `PROTOS=0:AUTO:-:0:AUTO:M,6:CAN11_500:CAN:500000:CAN:AM,…,10:KW1281:K:0:5BAUD@01:MX;NOTSUP=J1850_PWM,J1850_VPW`
- **Errors:** none. **App:** 4 s timeout, read once per connection. The manual selector offers only items with flag `M`.

#### `DETLOG? [from]` — detection log
- **Request:** `DETLOG?` (oldest stored entry first) or `DETLOG? <n>` (entries with sequence number ≥ n, decimal).
- **Response:** a header line, then as many entries as fit in one reply (400 bytes), separated by `\n`:
  - Header: `DETLOG=<first>-<end>;NEXT=<next>;NOW=<ms>`. `first` is the oldest stored sequence number and `end` is one past the newest; `NEXT` is the value to ask for next; the log is complete when `NEXT = end`. `NOW` is the device's `millis()` when answering, used to convert `T` to wall-clock time.
  - Attempt entry: `#<seq>,T=<ms>,R=<round>,K=A,P=<id>,PS=<pass>,Q=<request>,RES=<result>,PR=<probes>,RT=<first answer ms>,D=<duration ms>,X=<accepted>/<rejected>,RX=<reply excerpt>`. `X` holds bit masks of the adapter commands of that pass (`ATSP 0` for AUTO; `ATKW0`, `ATST FF` for KCOMPAT) that were answered `OK` or not, so co-processor support is visible in the log.
  - Round-end entry: `#<seq>,T=<ms>,R=<round>,K=E,P=<id or FF>,M=<mode>,RES=<result>,N=<attempts>,D=<duration ms>,V=<volts>,RX=<ATDP text or ABORTED>`.
- **Example:**
  ```
  DETLOG=0-2;NEXT=2;NOW=1705
  #0,T=1000,R=1,K=A,P=0,PS=AUTO,Q=0100,RES=OK,PR=1,RT=85,D=690,X=1/0,RX=41 00 BE 1F B8 10
  #1,T=1000,R=1,K=E,P=6,M=BOOT,RES=OK,N=1,D=695,V=12.4,RX=AUTO ISO 15765-4 (CAN 11/500)
  ```
- **Storage:** a ring buffer of the last 24 entries in RAM, cleared at reboot. Simulation: 24 entries are read in 8 pages.
- **Errors:** `ERR:FORMAT` when the argument is not a decimal number.
- **App:** 5 s per page, at most 40 pages. Used by "Export detection log". The export contains no VIN, location or network settings, and the device id is masked.

#### `DETECT` / `DETECT FULL` — retry / restart detection
- **Request:** `DETECT` (retry now: a short round, plus the K-Line compatibility pass) or `DETECT FULL` (restart detection with every supported protocol).
- **Responses:**
  - `OK`: round queued (it starts within one main-loop cycle).
  - `OK:CONNECTED`: `DETECT` while a session exists; nothing is done.
  - `OK:RUNNING`: a round is already running (`DETECT`, or `DETECT FULL` during a full user round).
  - `DETECT FULL` while connected closes the session first (as `OBDRESET`).
  - `DETECT FULL` during another kind of round aborts that round and starts the full one.
- **Errors:** `ERR:STANDBY`. **App:** 5 s timeout, high priority, no automatic retry (the user presses the button again).

#### `OBDRESET` — reset the diagnostic session
- **Request:** `OBDRESET`.
- **Behaviour:** aborts a running round, closes the protocol in the co-processor (`ATPC`), clears the session and starts a `USER` round.
- **Responses:** `OK`. **Errors:** `ERR:STANDBY`.
- **App:** 5 s timeout. Before 5.2.0 the only way to do this was `RESET`, which restarts the whole device.

#### `PROTO=<id>|AUTO` — manual protocol selection
- **Request:** `PROTO=3`, `PROTO=10`, `PROTO=AUTO` (1–2 hex digits).
- **Behaviour:**
  - The selection is stored in NVS (`OBD_PSEL`) and survives a reboot.
  - While no session exists, a running round is aborted and a new round tries only the selected protocol.
  - While connected, a different protocol closes the session and reconnects with it. Selecting `AUTO`, or the protocol already in use, keeps the session.
- **Responses:** `OK`; `OK:VOLATILE` (applied but not saved, e.g. NVS unavailable).
- **Errors:** `ERR:FORMAT`, `ERR:UNSUPPORTED` (not flagged `M`, e.g. J1850 `1`/`2`).
- **App:** offers only `PROTOS?` items with flag `M`, and asks for confirmation for `X` (experimental).

#### `PROTOCLR` — clear the cached protocol selection
- **Request:** `PROTOCLR`.
- **Behaviour:** forgets the manual selection (`OBD_PSEL`), the last working protocol (`OBD_PLAST`) and the hint; detection becomes fully automatic again. An existing session is not interrupted.
- **Responses:** `OK`. **Errors:** `ERR:NVS`.
- **App:** confirmation dialog. It also clears the protocol the app remembers for the active vehicle.

#### `PHINT=<id>|AUTO` — protocol hint from the app
- **Request:** `PHINT=3`.
- **Behaviour:** the protocol is tried first by the following rounds. It is not stored in NVS, never overrides `PROTO=`, and `AUTO` clears it.
- **Responses:** `OK`. **Errors:** `ERR:FORMAT`, `ERR:UNSUPPORTED`.
- **App:** the app stores the protocol that worked for each registered vehicle. It sends `PHINT=` once per vehicle and connection, only when the device has no ECU session, no manual selection and no round running, and neither its cached protocol nor its current hint is the remembered one (e.g. a second device, or after `PROTOCLR`). Experimental protocols are never hinted.

### 8.8 Receive-only body signals (5.3.0)

Available when `CAP?` `CMDS` contains `MON?`. The device listens to frames the car already broadcasts on CAN. No command here sends anything to the car. None of them waits for the OBD link. Listening stops 15 s after the last `MON…` command.

| Request | Reply | Notes |
|---|---|---|
| `MON?` | `MON=2;MAX=6;BITS=11;N=14;FR=31;BAD=0;LAY=0;ERR=NONE;SCAN=NONE;IDS=680,5A0` | `BITS` 0 = not a CAN session. `SCAN`: `NONE`, `RUN`, `DONE` |
| `MON+<id>` | `OK` | Watches one CAN identifier (hex). `ERR:FULL` above 6 |
| `MON=0` | `OK` | Clears the list and the error |
| `MONV?` | `N=14;AGE=220;ERR=NONE;680:8:4:<all>:<any>;5A0:0:0:-:-` | Last window. Each entry is `id:length:frames:all:any` |
| `MONSCAN=<ms>` | `OK` | 500–5000 ms, every identifier (up to 128). Live data pauses. `ERR:MOVING`, `ERR:BUSY` |
| `MONP=<index>` | `OFF=0;TOT=60;FR=900;BAD=0;ERR=NONE;<entries>;NEXT=8` | One page of the scan. `NEXT=-1` ends it. `ERR:BUSY`, `ERR:NO_SCAN` |
| `MONRAW?` | `RAW=<line>|<line>` | Up to 4 lines as received, for diagnosis |

- `all` is the AND of the payloads in the window and `any` is their OR: a bit set in `all` was always 1, a bit clear in `any` was always 0, anything else changed.
- `ERR`: `NONE`; `SILENT` (no frame); `FORMAT` (lines that cannot be read); `LINK` (the co-processor did not leave listening mode, session reset); `CONFLICT` (OBD errors followed, listening stopped).
- Common errors: `ERR:NO_OBD`, `ERR:NOT_CAN`, `ERR:FORMAT`.
- **App:** `BodySignalService` polls `MONV?` inside the live data cycle while a screen shows the signals. Which bit means what is learned per vehicle and stored on the phone (`body_signals_v1`).

## 9. Timeouts & retries summary

| Layer | Operation | Timeout | Retry |
|---|---|---|---|
| App | Handshake commands | 4 s | none (failure ⇒ legacy assumptions) |
| App | `STAT?` | 4 s | next poll in 20 s |
| App | `OBD/OBDH` (non-DTC) | 10 s | once on `ERR:BUSY` |
| App | `OBD/OBDH 03/07/0A` | 14 s | once on `ERR:BUSY` |
| App | Legacy v1 commands | 3–30 s (as before) | — |
| App | BLE reconnect | backoff 2, 4, 8, 15, 30, 30, 60, 60 s, then every 60 s | stops only on success or user disconnect; paused while the phone Bluetooth is off |
| App (5.3.0) | `MON…` | 8 s | next live cycle |
| Firmware (5.3.0) | Listening window | 400 ms every 1.5 s (10 s after 5 silent windows) | — |
| Firmware | passthrough | 3000 / 5000 ms | — |
| Firmware | AT helpers (`ATH1/ATH0/ATSH/ATDPN`) | 1000 ms | — |
| App (5.2.0) | `DET?`, `PROTOS?` | 4 s | `DET?` polled every 2 s while running or visible |
| App (5.2.0) | `DETLOG?` page | 5 s | up to 40 pages |
| App (5.2.0) | `DETECT`, `OBDRESET`, `PROTO=`, `PROTOCLR`, `PHINT=` | 5 s | none (user action); `DET?` refreshed 600 ms later |
| Firmware (5.2.0) | Probe per attempt: CAN | 1.5 s | 2 probes (only on silence or corrupt data), 300 ms before the next protocol |
| Firmware (5.2.0) | Probe per attempt: KWP fast | 3 s | 2 probes, 1 s apart; 1.5 s recovery |
| Firmware (5.2.0) | Probe per attempt: 5-baud (ISO 9141-2, KWP) | 6 s | 2 probes, 2.5 s apart; 2.5 s recovery |
| Firmware (5.2.0) | Automatic search | 12 s (extended while `SEARCHING...`) | 1 probe |
| Firmware (5.2.0) | Rounds while no ECU answers | short round every 5 s; full rounds after 60, 120, 240, then every 300 s | immediately after an engine start (voltage rise) |

## 10. Compatibility

| App | Firmware | Behaviour |
|---|---|---|
| Old app (v1) | New firmware (v2) | Works: all v1 commands unchanged except the fixes in §7 (no fabricated `0`; `DTCCLR` refused while moving). |
| New app | Old firmware (v1) | Works in **legacy mode**: VIN/MIL/`03`/`DTCS?`, 4 live metrics, clearly marked unsupported features (pending, permanent, freeze frame, ECU discovery, Mode 06). |
| New app | New firmware (v2) | Full feature set. |
| Old app (5.1.0) | Firmware 5.2.0 | Works. New reply fields are ignored, new commands are never sent. Detection runs on its own in the firmware. |
| New app | Firmware 5.1.0 | Works. The detection tools are hidden behind a notice asking for 5.2.0. The connection state uses `STAT?`/OBD replies as before. |
| New app | Firmware 5.2.x | Everything except real doors and lights; the setup screen asks for 5.3.0. |
| New app | Firmware 5.3.0 | Full feature set (§8.7, §8.8). |
| Old app (5.2.x) | Firmware 5.3.0 | Works. It never sends `MON` commands, so the device never listens. |
| Older app | Firmware 5.4.0 | Works. A refused clear is shown with the firmware text. In deep sleep the device cannot be found until the engine starts. |

There are **no breaking changes**. The legacy `02` command keeps its (misleading) v1 response for old apps; the new app never presents it as freeze-frame data.
