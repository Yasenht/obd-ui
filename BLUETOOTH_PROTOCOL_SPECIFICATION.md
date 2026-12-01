# Bluetooth Protocol Specification — App ⇄ Freematics ONE+ (firmware_v5/telelogger)

| Item | Value |
|---|---|
| Protocol version | **2** (`BLE_PROTOCOL_VERSION` in `telelogger.ino`) — fully backward compatible with **v1** |
| Firmware | `telelogger 5.1.0` (`FIRMWARE_NAME`/`FIRMWARE_VERSION` in `telelogger.ino`) |
| App implementation | `lib/ble_obd_service.dart` (transport, queue, framing, tags, handshake), `lib/services/diagnostic_scan_service.dart` (OBD/UDS usage), `lib/obd_frames.dart` (frame decoding) |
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
* The app enables tags only when `CAP?` reports `TAGS=1`. Tags are base-36 counters (`1`…`zz`). If a tag would make the write exceed 20 bytes, the request is sent untagged.
* The app discards any frame whose tag does not match the in-flight request (late reply to a timed-out request) and counts it in `stats.staleDiscarded`.

## 3. Command queue & concurrency (app side)

* One command in flight at a time; additional commands wait in a priority queue: `high` (handshake / user) → `normal` (diagnostics) → `low` (live polling, `STAT?`).
* Limits: 24 queued commands total, 6 `low` commands; beyond that the request fails immediately with `ObdErrorKind.busy` (prevents request accumulation).
* Live polling is skipped while a comprehensive scan runs, so diagnostic scans and live data never interleave on the bus.
* `STAT?` keep-alive polling (every 20 s) runs only when the queue is empty.

## 4. Firmware-side scheduling (v2)

`processBLE()` is called both from the main loop (safe) and from `OBD::idleTasks()` **while an OBD request to the co-processor is in flight** (unsafe). In v1 the `01xx` command could start a second OBD transaction inside the first one, corrupting the UART exchange.

v2 rule: commands that need the OBD link (`OBD`, `OBDH`, `UDS`, `PROTO?`, and `01xx` when no fresh cached value exists) received in the unsafe context are **deferred** into a single slot and answered at the next safe `processBLE()` call (normally within one main-loop cycle, ≤ 1 s while driving, ≤ 5 s when stationary). If the slot is occupied the new command is answered `ERR:BUSY`. Commands that do not touch the OBD link are answered immediately.

On BLE disconnect the firmware drops queued commands of the previous connection.

## 5. Handshake (app)

| Step | Command | Timeout | Notes |
|---|---|---|---|
| 1 | `ATE0` | 4 s | disable echo |
| 2 | `ON` | 4 s | leave standby (existing v1 command) |
| 3 | `VER?` | 4 s | `ERROR`/no parse → **v1 legacy mode** (tags off, limited features) |
| 4 | `CAP?` | 4 s | v2 only; enables tags if `TAGS=1` |
| 5 | `STAT?` | 4 s | v2 only; sets vehicle-link state |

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
| `ERR:MOVING` | v2 | `DTCCLR` refused because the last fresh speed reading was > 0 | `safetyBlocked` |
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
| `SSID?`, `SSID=`, `WPWD?`, `WPWD=` | value / `OK` | Wi-Fi settings (NVS) | — |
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
| `DTCCLR` | `OK` | Request DTC clear (Mode 04) — executed in the main loop when OBD is ready | **Safety guard:** `ERR:MOVING` when the last fresh speed reading is > 0. App also requires explicit user confirmation. |

## 8. New commands (v2)

### 8.1 `VER?` — firmware identity
* Response: `FW=<name> <version>;BLEP=<protocol>;BUILD=<__DATE__>`
* Example: `VER?` → `FW=telelogger 5.1.0;BLEP=2;BUILD=Dec  1 2026`

### 8.2 `CAP?` — capability discovery
* Response: `;`-separated `KEY=VALUE` list.

| Key | Meaning |
|---|---|
| `BLEP` | Protocol version |
| `OBD`, `GNSS`, `MEMS`, `STORAGE`, `WIFI` | Compile-time features (1/0) |
| `DEV` | Device type reported by the co-processor (`sys.devType`) |
| `MTU` | Current negotiated MTU |
| `TAGS` | 1 = request tags supported |
| `CMDS` | v2 commands: `VER?,CAP?,STAT?,PROTO?,OBD,OBDH,UDS` |
| `OBDMODES` | Passthrough whitelist: `01,02,03,05,06,07,09,0A` |
| `UDS` | UDS whitelist: `1901,1902,22` |
| `MAXRESP` | Max response bytes (400) |

Example: `BLEP=2;OBD=1;GNSS=1;MEMS=1;STORAGE=1;WIFI=1;DEV=14;MTU=247;TAGS=1;CMDS=VER?,CAP?,STAT?,PROTO?,OBD,OBDH,UDS;OBDMODES=01,02,03,05,06,07,09,0A;UDS=1901,1902,22;MAXRESP=400`

### 8.3 `STAT?` — runtime state (distinguishes Bluetooth link from vehicle link)
* Response: `OBD=<0|1>;STBY=<0|1>;WORK=<0|1>;GPS=<0|1>;MEMS=<0|1>;STOR=<0|1>;V=<volts>;UP=<ms>;OBDERR=<n>;OBDTO=<n>;VIN=<0|1>`
* `OBD=1` means the co-processor completed OBD initialisation with the vehicle. `V` is the device-measured voltage (ATRV/ADC).
* App mapping: `STBY=1` → `VehicleLinkState.standby`; `OBD=1` → `active`; `OBD=0` → `noResponse`.

### 8.4 `PROTO?` — negotiated vehicle protocol
* Executes `ATDPN` and `ATDP` on the co-processor (needs the OBD link; deferred when unsafe).
* Response: `DPN=<code>;DP=<description>` e.g. `DPN=A6;DP=AUTO, ISO 15765-4 (CAN 11/500)`; unknown parts are `?`.
* App: last hex digit 6–9 → CAN (6/8 = 11-bit).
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
* Requires an 11-bit CAN protocol (`ATDPN` ending in 6 or 8) → otherwise `ERR:PROTOCOL`.
* Sequence on the co-processor: `ATDPN` → `ATSH <hdr>` → request → `ATSH 7DF` (restore functional header).
* Response: raw reply (e.g. `59 02 FF 03 01 00 2F` or negative `7F 19 11`).
* The app only sends UDS when the user explicitly enables the "enhanced scan (experimental)" option, and only to ECUs that already answered OBD requests.

## 9. Timeouts & retries summary

| Layer | Operation | Timeout | Retry |
|---|---|---|---|
| App | Handshake commands | 4 s | none (failure ⇒ legacy assumptions) |
| App | `STAT?` | 4 s | next poll in 20 s |
| App | `OBD/OBDH` (non-DTC) | 10 s | once on `ERR:BUSY` |
| App | `OBD/OBDH 03/07/0A` | 14 s | once on `ERR:BUSY` |
| App | Legacy v1 commands | 3–30 s (as before) | — |
| App | BLE reconnect | backoff 2, 4, 8, 15, 30, 30, 60, 60 s | stops after 8 attempts or user disconnect |
| Firmware | passthrough | 3000 / 5000 ms | — |
| Firmware | AT helpers (`ATH1/ATH0/ATSH/ATDPN`) | 1000 ms | — |

## 10. Compatibility

| App | Firmware | Behaviour |
|---|---|---|
| Old app (v1) | New firmware (v2) | Works: all v1 commands unchanged except the fixes in §7 (no fabricated `0`; `DTCCLR` refused while moving). |
| New app | Old firmware (v1) | Works in **legacy mode**: VIN/MIL/`03`/`DTCS?`, 4 live metrics, clearly marked unsupported features (pending, permanent, freeze frame, ECU discovery, Mode 06). |
| New app | New firmware (v2) | Full feature set. |

There are **no breaking changes**. The legacy `02` command keeps its (misleading) v1 response for old apps; the new app never presents it as freeze-frame data.
