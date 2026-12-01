# Device Capabilities — Freematics ONE+ Model B with firmware_v5/telelogger 5.1.0

**Evidence levels used below:**
- **[code]**: verified in the firmware or library source.
- **[build]**: verified by compiling.
- **[vendor]**: stated by Freematics documentation; not verified on this unit.
- **[runtime]**: reported by the device at runtime through `CAP?`/`STAT?`. The app shows these values in Device Management.
- **[untested]**: no hardware or vehicle test has been performed.

## 1. Hardware

| Component | Details | Evidence |
|---|---|---|
| Main MCU | ESP32, Arduino-ESP32 2.0.5 / ESP-IDF 4.4.2. Board profile `esp-wrover-kit`, 160 MHz (`board_build.f_cpu`). | [code][build] |
| Flash | 3 MB application partition (`huge_app.csv`). The build uses 48.1 % of it. | [build] |
| RAM | 320 KB DRAM; 15.9 % used statically. PSRAM is not enabled (`BOARD_HAS_PSRAM` is commented out), so the data buffer is 32 × 256 B. | [code][build] |
| OBD interface | STM32 co-processor using an ELM327-like AT dialect over UART or SPI (`CLink_UART` / `CLink_SPI`, chosen at boot by `sys.begin()`). Reports `devType`. | [code] |
| Bluetooth | BLE 4.2 GATT server only: service ABF0, FFE1 (write, 20 B), FFE2 (notify). No Bluetooth Classic SPP in this firmware. | [code] |
| Wi-Fi | ESP32 Wi-Fi, used for telemetry upload and the optional HTTP server (`ENABLE_HTTPD 0`). | [code] |
| GNSS | Internal or external GNSS (`gpsBeginExt` / `gpsBegin`). Model B includes a GNSS receiver. | [code][vendor] |
| Motion sensor | ICM-42627 or ICM-20948, detected at boot. | [code][vendor] |
| Storage | microSD (`STORAGE_SD`) or SPIFFS. | [code][vendor] |
| Cellular | SIM5360/SIM7600/SIM7070 drivers exist. Cellular is a Model H feature, so Model B is not expected to have a modem; `initCell()` fails gracefully. | [code][vendor] |
| Voltage | `BATT` reads the device ADC. `STAT?` V uses ATRV or the ADC depending on `devType`. Both are device measurements, not ECU PID 0142. | [code] |

## 2. Supported vehicle protocols (co-processor)

From the `OBD_PROTOCOLS` enum in `utility/OBD.h` [code]:

| Protocol | Status |
|---|---|
| ISO 15765-4 CAN 11-bit 500k / 250k | Supported (auto-detected). |
| ISO 15765-4 CAN 29-bit 500k / 250k | Supported. |
| ISO 9141-2 | Supported. |
| ISO 14230-4 KWP2000 (5-baud and fast init) | Supported. |
| SAE J1939 | Supported (heavy duty). It is not used by this app. |
| Raw ISO 11898 CAN | Listed in the enum. |
| SAE J1850 PWM / VPW | Not supported: absent from the enum. |
| `PROTO_VAG_KW1281` (0x10) | Enum value only. It is not implemented in this firmware. |

## 3. Capability matrix

The status columns are:

- **Direct**: works with the hardware, firmware 5.1.0 and this app.
- **Vehicle-dep.**: depends on what the vehicle's ECUs support.
- **FW mod**: needed firmware changes; this work made them.
- **Extra lib**: needs an additional library.
- **OEM data**: needs manufacturer-specific data.
- **Extra HW**: needs additional hardware.
- **Not feasible**: not achievable in the current configuration.

| Capability | Direct | Vehicle-dep. | FW mod | Extra lib | OEM data | Extra HW | Not feasible | Notes |
|---|---|---|---|---|---|---|---|---|
| Mode 01 live PIDs (dynamic discovery) | ✔ | ✔ | ✔ (passthrough) | | | | | Only PIDs listed in 0100/0120/… are polled. On v1 firmware, 8 PIDs come back firmware-normalised. |
| Mode 02 freeze frame | ✔ | ✔ | ✔ | | | | | v1 `02` returned a copy of the DTC list and was not a freeze frame. |
| Mode 03 stored DTCs (multi-ECU) | ✔ | ✔ | ✔ (`OBDH`) | | | | | Per-ECU attribution needs headers (`ATH1`) [untested]. |
| Mode 04 clear DTCs | ✔ | | | | | | | Requires user confirmation; refused while moving. |
| Mode 05 O2 tests | | ✔ | ✔ (allowed) | | | | | Non-CAN vehicles only; the app does not decode it yet. |
| Mode 06 monitor results | ✔ | ✔ | ✔ | | | | | CAN only. Pass/fail is decoded; unit scaling is not. |
| Mode 07 pending DTCs | ✔ | ✔ | ✔ | | | | | |
| Mode 08 control tests | | | | | | | ✔ (by policy) | Refused (`ERR:DENIED`) for safety. |
| Mode 09 VIN / ECU name / CAL-ID | ✔ | ✔ | ✔ | | | | | VIN is cached at boot and falls back to 0902. ECU name comes from 090A. |
| Mode 0A permanent DTCs | ✔ | ✔ (2010+ CAN mostly) | ✔ | | | | | |
| MIL and readiness monitors | ✔ | ✔ | | | | | | v1 returned byte A only, so there was no readiness data. |
| ECU discovery | ✔ | ✔ | ✔ | | | | | Only emission-related ECUs that answer functional OBD requests (7E8–7EF). |
| UDS 0x19 / 0x22 read-only | ✔ (experimental) | ✔ | ✔ | | ✔ (DIDs) | | | 11-bit CAN, 7E0–7E7 only, default session [untested]. |
| ABS / SRS / ESC / EPS / TPMS / BCM DTCs | | ✔ | | | ✔ | | | These usually need OEM addressing, gateway access or extended sessions. They are shown as "unsupported", never as healthy. |
| Odometer (PID A6) | ✔ | ✔ (rare, newer vehicles) | | | ✔ (OEM DIDs) | | | Falls back to manual entry or an estimate. 0131 is never presented as the odometer. |
| Battery voltage (device) | ✔ | | | | | | | `BATT` (ADC). |
| Control module voltage (ECU) | ✔ | ✔ | | | | | | PID 0142, labelled separately from device voltage. |
| Transmission gear / fluid temp | | ✔ | | | ✔ | | | Generic PIDs are rarely supported; manufacturer PIDs are needed. |
| Tyre pressure | | | | | ✔ | | | Not available through generic OBD-II. |
| Individual wheel speeds | | | | | ✔ | | | ABS module data, manufacturer-specific. |
| Hybrid/EV battery | ✔ (PID 5B) | ✔ | | | ✔ (detailed) | | | |
| DPF / EGR / EVAP status | ✔ (PIDs and readiness) | ✔ | | | | | | |
| GPS in the app | | | ✔ (not done) | | | | | The device has GNSS (`LAT`/`LNG` commands), but the app does not poll it yet. Future work. |
| Accelerometer in the app | ✔ (`ACC`, `GF`) | | | | | | | Not used by the app yet. |
| On-device trip logging and retrieval | | | ✔ (not done) | | | | | Logs go to SD in Freematics binary format. BLE file transfer is not implemented. |
| Continuous background monitoring on phone | | | | ✔ (background BLE) | | | | Needs OS background modes and a plugin. Not implemented. |
| ECU coding / programming / odometer change | | | | | | | ✔ (by policy) | Explicitly prohibited. |

## 4. Throughput and timing (estimates, [untested])

- **BLE:** one command in flight. About 20 notifications/s practical. A 400 B reply needs 2 notifications at MTU 247, or 20 at MTU 23.
- **Live polling (v2):** every 2 s. Fast-tier PIDs are read every tick, medium every 3rd tick, slow every 10th. On CAN, up to 5 PIDs go in one request, so a typical tick is 1–3 OBD requests.
- **Firmware's own polling:** the main loop already reads 8 PIDs per 1–5 s cycle, so the bus is shared.
- **Deferral latency:** commands that need the OBD link wait at most one loop cycle (about 1 s while moving, up to 5 s when stationary).

## 5. Hardware limitations

- **Single OBD channel.** Generic OBD-II reaches emission-related ECUs only. The OBD connector's CAN may be gatewayed, which hides chassis and body modules.
- **No J1850.** Some pre-2008 US Ford and GM vehicles cannot be read.
- **Small command limits.** The 20-byte command write limits passthrough requests to 12 hex digits (multi-PID: 5 PIDs).
- **No PSRAM.** This build can buffer about 30 s of telemetry.
- **Standby behaviour.** The device enters standby after a stationary timeout and restarts on wake, so BLE drops and reconnects.
