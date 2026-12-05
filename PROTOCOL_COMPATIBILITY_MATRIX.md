# Protocol Compatibility Matrix — Freematics ONE+ Model B, telelogger 5.2.0

This file records the actual support status of every relevant diagnostic protocol. It keeps two questions apart:

- **Implemented:** the firmware and app contain the code, it compiles, and it passes the simulation tests.
- **Verified:** it has been shown to work on a real Freematics ONE+ and a real vehicle.

**No protocol has been verified on hardware or on a vehicle.** No Freematics device and no test vehicle were available during this work. Every "Physical Hardware Test Status" and "Real Vehicle Test Status" below is therefore **Not performed**.

Related documents:
- `PROTOCOL_DETECTION_ANALYSIS.md`: why detection failed on the Golf Mk4.
- `FIRMWARE_MODIFICATIONS.md` Part 2: what changed in the firmware.
- `TEST_REPORT.md` §12–§13: the hardware and vehicle test procedures.

## Support classifications

These are the classifications the spec requires, used exactly as worded:

| Classification | Meaning here |
|---|---|
| Fully Implemented and Hardware-Verified | Implemented and confirmed on a real device and vehicle. **Nothing is in this class yet.** |
| Implemented but Requires Physical Testing | Implemented, compiled and simulation-tested. Not yet run on hardware. |
| Already Supported | Worked before this change, through code that was not modified. |
| Partially Supported | Some of the protocol works, or it works only in a restricted way. |
| Requires Firmware Changes | Needs firmware that cannot be changed here (the closed OBD co-processor). |
| Requires Additional Libraries | Needs a protocol stack that is not in the repository. |
| Requires Additional Hardware | The ONE+ Model B lacks the physical interface. |
| Not Supported | Not available in this configuration. |

## Summary

`ATSP` id is the number in the Freematics `OBD_PROTOCOLS` enum (`utility/OBD.h`). It is used by `PROTO=`, `PROTOS?` and `DETLOG?`.

| Protocol | ATSP id | Before (5.1.0) | After (5.2.0) | Auto detection | Manual selection | Hardware-verified |
|---|---|---|---|---|---|---|
| Co-processor automatic search | 0 | Already Supported | Implemented but Requires Physical Testing | Yes | Yes (`AUTO`) | No |
| ISO 15765-4 CAN 11-bit 500 kbps | 6 | Already Supported (auto search only) | Implemented but Requires Physical Testing | Yes | Yes | No |
| ISO 15765-4 CAN 29-bit 500 kbps | 7 | Already Supported (auto search only) | Implemented but Requires Physical Testing | Yes | Yes | No |
| ISO 15765-4 CAN 11-bit 250 kbps | 9 | Already Supported (auto search only) | Implemented but Requires Physical Testing | Yes | Yes | No |
| ISO 15765-4 CAN 29-bit 250 kbps | 8 | Already Supported (auto search only) | Implemented but Requires Physical Testing | Yes | Yes | No |
| ISO 14230-4 KWP2000 fast init | 5 | Partially Supported | Implemented but Requires Physical Testing | Yes | Yes | No |
| ISO 14230-4 KWP2000 5-baud init | 4 | Partially Supported | Implemented but Requires Physical Testing | Yes | Yes | No |
| ISO 9141-2 | 3 | Partially Supported | Implemented but Requires Physical Testing | Yes | Yes | No |
| VAG KW1281 (address 0x01) | 10 | Not Supported | Partially Supported (experimental) | No (by design) | Yes, with a warning | No |
| VW KWP2000 on K-Line (address 0x01) | — | Not Supported | Requires Firmware Changes | No | No | No |
| SAE J1850 PWM | — | Not Supported | Requires Additional Hardware | No | No (listed as `NOTSUP`) | — |
| SAE J1850 VPW | — | Not Supported | Requires Additional Hardware | No | No (listed as `NOTSUP`) | — |
| ISO 15765-2 ISO-TP (transport) | — | Already Supported | Already Supported | n/a | n/a | No |
| ISO 14229 UDS (read-only subset) | — | Partially Supported | Partially Supported (11-bit check fixed) | n/a | n/a | No |
| SAE J1939 | 0xB | Partially Supported (library only) | Partially Supported (library only) | No | No | No |
| Raw ISO 11898 CAN | 0xC–0xF | Partially Supported (library only) | Partially Supported (library only) | No | No | No |

Why "Partially Supported" before 5.2.0 for K-Line: the co-processor implements these protocols. However, the ESP32 waited only 1 s for the first answer, while a 5-baud initialization needs about 2.3–3.0 s. It also restarted the co-processor every cycle and read stale replies. Detection on these vehicles was therefore unreliable or impossible (`PROTOCOL_DETECTION_ANALYSIS.md` §4).

The first round always tries the co-processor's own automatic search, which is the 5.1.0 behaviour. So vehicles that already worked keep connecting the same way (see "Regression" below).

---

## 1. Automatic search and CAN (ISO 15765-4)

| Field | Automatic search | CAN 11/500 | CAN 29/500 | CAN 11/250 | CAN 29/250 |
|---|---|---|---|---|---|
| Protocol Name | Co-processor automatic search | ISO 15765-4 CAN 11-bit 500 kbps | ISO 15765-4 CAN 29-bit 500 kbps | ISO 15765-4 CAN 11-bit 250 kbps | ISO 15765-4 CAN 29-bit 250 kbps |
| Communication Type | Whatever the co-processor finds (CAN first, then K-Line) | CAN, ISO-TP | CAN, ISO-TP | CAN, ISO-TP | CAN, ISO-TP |
| Required Hardware Interface | Co-processor CAN and K-Line transceivers | CAN transceiver, OBD pins 6/14 (built in) | same | same | same |
| Initialization Method | `ATSP 0`, then a validated `0100` (12 s probe; the link extends the wait while `SEARCHING...` is printed) | `ATSP 6` + `0100`, probe 1.5 s, 2 probes, 200 ms retry delay, 300 ms recovery | `ATSP 7`, same timing | `ATSP 9`, same timing | `ATSP 8`, same timing |
| Existing Firmware Support | `obd.init()` default path | Inside the co-processor's auto search | same | same | same |
| Support Before Modification | Already Supported (1 s probe, `ATSP 0` never sent) | Already Supported, reachable only through the auto search | same | same | same |
| Support After Modification | Second step of every full round, first step of short rounds when nothing is cached. `ATSP 0` is sent explicitly. Protocol identified from the `ATDP` text. | Explicit attempt in full rounds; cached first when it worked before; manual selection | same | same | same |
| Automatic Detection Support | Yes | Yes | Yes | Yes | Yes |
| Manual Selection Support | Yes (`PROTO=AUTO`, the default) | Yes (`PROTO=6`) | Yes (`PROTO=7`) | Yes (`PROTO=9`) | Yes (`PROTO=8`) |
| Known Limitations | The search order inside the co-processor is closed and unknown. A stored `ATSP` survives `ATZ` on ELM-style adapters, which is why 5.2.0 sends `ATSP 0`. | ELM327 numbers 8/9 the other way round. 5.2.0 takes the bit width from the `ATDP` text, never from the number alone. | same | same | same |
| Implementation Status | Implemented (`obdBuildCandidates`, `obdOptionsFor`) | Implemented (`OBD_PROTOCOL_TABLE`) | same | same | same |
| Compilation Test Status | Compiled (5.2.0 build SUCCESS); host tests pass | same | same | same | same |
| Physical Hardware Test Status | Not performed | Not performed | Not performed | Not performed | Not performed |
| Real Vehicle Test Status | Not performed | Not performed | Not performed | Not performed | Not performed |

**Classification: Implemented but Requires Physical Testing** (all five).

## 2. K-Line OBD protocols (ISO 9141-2, ISO 14230-4)

| Field | ISO 9141-2 | KWP2000 5-baud | KWP2000 fast |
|---|---|---|---|
| Protocol Name | ISO 9141-2 | ISO 14230-4 KWP2000, 5-baud init | ISO 14230-4 KWP2000, fast init |
| Communication Type | K-Line, 10.4 kbaud, checksum | K-Line, 10.4 kbaud, checksum | K-Line, 10.4 kbaud, checksum |
| Required Hardware Interface | K-Line transceiver, OBD pin 7 (built in) | same | same |
| Initialization Method | `ATSP 3`; the co-processor sends address 0x33 at 5 baud. Probe 6 s, 2 probes, 2.5 s retry delay, 2.5 s recovery. | `ATSP 4`; 5-baud to 0x33. Same timing. | `ATSP 5`; 25 ms low + 25 ms high + StartCommunication. Probe 3 s, 2 probes, 1 s retry delay, 1.5 s recovery. |
| Existing Firmware Support | Co-processor protocol 3 | Co-processor protocol 4 | Co-processor protocol 5 |
| Support Before Modification | Partially Supported (1 s probe; immediate retry; `ATZ` every cycle; stale replies) | same | Partially Supported (reachable only through the auto search; 1 s probe) |
| Support After Modification | Explicit attempt with K-Line timing. K-Line compatibility pass (`ATKW0`, `ATST FF`) when a K-Line attempt showed signs of an ECU. Stale input flushed. BLE stays responsive during the wait. | same | Explicit attempt with its own timing |
| Automatic Detection Support | Yes (full rounds; cached after success) | Yes | Yes |
| Manual Selection Support | Yes (`PROTO=3`) | Yes (`PROTO=4`) | Yes (`PROTO=5`) |
| Known Limitations | Keep-alive, checksum and P1–P4 timing run inside the closed co-processor. Support for `ATKW0`/`ATST` is unknown; the reply (`OK` or `?`) is logged in `DETLOG?` `X=`. A full round on a silent K-Line vehicle takes about 60 s. | same | Some ECUs accept only 5-baud init |
| Implementation Status | Implemented | Implemented | Implemented |
| Compilation Test Status | Compiled; host tests pass, including a simulated Golf-like ECU whose first 5-baud answer takes 2.6 s | same | same |
| Physical Hardware Test Status | Not performed | Not performed | Not performed |
| Real Vehicle Test Status | Not performed | Not performed | Not performed |

**Classification: Implemented but Requires Physical Testing** (all three).

## 3. Volkswagen manufacturer protocols

| Field | VAG KW1281 | VW KWP2000 on K-Line |
|---|---|---|
| Protocol Name | VAG KW1281 ("KWP1281") | VW KWP2000 (KWP-1089/2089 style) at ECU address 0x01 |
| Communication Type | K-Line, 5-baud init to 0x01, block protocol with complement acknowledgement, 9600/10400 baud | K-Line, ISO 14230 framing with manufacturer services |
| Required Hardware Interface | K-Line (built in) | K-Line (built in) |
| Initialization Method | `ATSP 10`, then a `010D` read, as in Freematics' own sample `simple_obd_test.ino`. Probe 8 s, 2 probes, 3 s recovery. | 5-baud init to address 0x01 (would need `ATIIA 01` or an equivalent, if the co-processor supports it) |
| Existing Firmware Support | Enum value `PROTO_VAG_KW1281 = 0x10` only | None |
| Support Before Modification | Not Supported (never attempted) | Not Supported |
| Support After Modification | Experimental manual option. Never part of automatic detection, never cached. The app asks for confirmation. | Not implemented |
| Automatic Detection Support | No, deliberately | No |
| Manual Selection Support | Yes (`PROTO=10`, flagged `X` in `PROTOS?`) | No |
| Known Limitations | What the co-processor does with `ATSP 10` is undocumented. Even if init succeeds, generic OBD reads may not map to KW1281 measuring blocks. No VW fault-code reading is implemented. | Needs physical addressing (0x01) and manufacturer services, which the co-processor's AT interface does not document |
| Implementation Status | Implemented (init and probe only) | Not implemented |
| Compilation Test Status | Compiled; host tests cover selection and the probe | n/a |
| Physical Hardware Test Status | Not performed | Not performed |
| Real Vehicle Test Status | Not performed | Not performed |

**Classification:**
- KW1281: **Partially Supported** (experimental init only). Full VW diagnostics need **Requires Firmware Changes** (a documented KW1281 API in the co-processor), or **Requires Additional Hardware** plus **Requires Additional Libraries** (a K-Line transceiver such as an L9637D on a free ESP32 UART, plus a KW1281 stack).
- VW KWP2000: **Requires Firmware Changes** (see above). Read-only access to address 0x01 should be tried only after `ATIIA` support is confirmed on the device.

## 4. Not supported by the hardware

| Field | SAE J1850 PWM | SAE J1850 VPW |
|---|---|---|
| Protocol Name | SAE J1850 PWM (41.6 kbps) | SAE J1850 VPW (10.4 kbps) |
| Communication Type | Differential PWM bus, pins 2/10 | Single-wire VPW bus, pin 2 |
| Required Hardware Interface | J1850 PWM transceiver | J1850 VPW transceiver |
| Initialization Method | None (bus arbitration) | None |
| Existing Firmware Support | None: absent from `OBD_PROTOCOLS` and from the co-processor API | same |
| Support Before Modification | Not Supported | Not Supported |
| Support After Modification | Not Supported. Reported by `PROTOS?` as `NOTSUP=J1850_PWM,J1850_VPW` and explained in the app. | same |
| Automatic Detection Support | No | No |
| Manual Selection Support | No (`PROTO=1` / `PROTO=2` → `ERR:UNSUPPORTED`) | same |
| Known Limitations | Mostly pre-2008 Ford (PWM) and GM/Chrysler (VPW) vehicles. These cannot be read with the ONE+ Model B. | same |
| Implementation Status | Not implemented, by necessity | same |
| Compilation Test Status | n/a | n/a |
| Physical Hardware Test Status | n/a | n/a |
| Real Vehicle Test Status | n/a | n/a |

**Classification: Requires Additional Hardware.** With the hardware as it is: **Not Supported**.

## 5. Transport, diagnostic and other layers

| Field | ISO 15765-2 ISO-TP | ISO 14229 UDS (read-only) | SAE J1939 | Raw ISO 11898 CAN |
|---|---|---|---|---|
| Protocol Name | ISO-TP segmentation | Unified Diagnostic Services | Heavy-duty vehicle network | Raw CAN 11/29-bit at 500/250 kbps |
| Communication Type | Transport over CAN | Application layer over ISO-TP | CAN 29-bit, 250 kbps | CAN |
| Required Hardware Interface | CAN (built in) | CAN (built in) | CAN (built in) | CAN (built in) |
| Initialization Method | Handled by the co-processor | Default session only; `UDS 7E0..7E7` with services 19 01, 19 02, 22 | `ATSP B` (library `init(PROTO_J1939)`) | `ATSP C`–`F` |
| Existing Firmware Support | Co-processor; the app reassembles headered multi-frame replies (`obd_frames.dart`) | `bleUdsRequest` (5.1.0) | Library enum and init | Library enum |
| Support Before Modification | Already Supported | Partially Supported. The 11-bit check accepted ATDPN `8`, which is CAN 29/250 in the Freematics enum. | Partially Supported (library only) | Partially Supported (library only) |
| Support After Modification | Already Supported (unchanged) | Partially Supported. 11-bit CAN is now taken from the `ATDP` text or the detected bit width. | Unchanged | Unchanged |
| Automatic Detection Support | n/a | n/a | No (not an OBD-II light-vehicle protocol) | No |
| Manual Selection Support | n/a | n/a | No | No |
| Known Limitations | Long replies are limited by the 400-byte BLE response | No session control, security access or writes, by policy. 7E0–7E7 only. Experimental. | Not used by telelogger or the app | Not a diagnostic protocol |
| Implementation Status | Existing | Existing, fixed | Existing (unused) | Existing (unused) |
| Compilation Test Status | Compiled | Compiled; app tests cover the bus derivation | Compiled | Compiled |
| Physical Hardware Test Status | Not performed | Not performed | Not performed | Not performed |
| Real Vehicle Test Status | Not performed | Not performed | Not performed | Not performed |

---

## 6. Volkswagen Golf Mk4 (2002): what applies

| Variant | Expected diagnostic access | What 5.2.0 does | Status |
|---|---|---|---|
| Petrol, EU or US (EOBD/OBD-II) | ISO 9141-2 or KWP2000 (5-baud or fast) on K-Line, address 0x33 | Full rounds try KWP fast, KWP 5-baud and ISO 9141-2 with K-Line timing, then the compatibility pass. The working protocol is cached for the next start. | Implemented but Requires Physical Testing |
| Diesel TDI (EDC15), EU, before EOBD | Possibly no generic OBD; VW KW1281 or VW KWP2000 at address 0x01 only | Generic protocols fail with a logged reason. The user can try the experimental KW1281 option manually. | Partially Supported (experimental); full support Requires Firmware Changes |
| Any variant with an interrupted K-Line (e.g. an aftermarket radio harness) | None until the wiring is repaired | All K-Line attempts fail with TIMEOUT. The test procedure includes a pin-7 check. | Not fixable in firmware |

**First field log (2026-12-05, see `TEST_REPORT.md` §12):** `ATSP 10` is answered with `?`, so **VAG KW1281 is not supported by this co-processor** (H3 result for `ATSP 10`). The K-Line attempts answered `BUS INIT: ...ERROR` with line breaks inside it. 5.2.0 misclassified that reply as `BUS_ERROR`, so the compatibility pass was not reached; **5.2.1 fixes this** (`FIRMWARE_MODIFICATIONS.md` §54). The user confirmed the car is **petrol**, so the first row applies unless the K-Line is interrupted (whether the radio is original is unknown). **Second log with 5.2.1:** the compatibility pass ran, but the co-processor rejects `ATKW0` and `ATST FF` (and `ATSP 10`), and the Golf still did not connect. The firmware has no further K-Line option. The open question, car K-Line versus co-processor, needs a generic ELM327 test on the same car (`TEST_REPORT.md` §12).

**The Golf Mk4 issue has not been confirmed fixed on the car.** Use the procedure in `TEST_REPORT.md` §13 (R1) and export the detection log (app: Device management → "Export detection log") to identify which case applies.

## 7. Regression notes for vehicles that already worked

- The first boot round is the 5.1.0 path: the automatic search with the default protocol. A CAN vehicle connects in the first attempt (simulation: 695 ms).
- From then on, the protocol cached in NVS is tried first, and a CAN vehicle connects with one attempt of up to 1.5 s.
- The default `COBD::init()` call, as used by the other `firmware_v5` sketches, keeps its original behaviour (`010D`, 1 s, 1–2 probes). Library test: `legacy_init_unchanged_for_can_vehicle`.
- All 5.1.0 BLE commands are unchanged. The only changes are additive reply fields.
