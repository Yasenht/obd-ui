# Feature Recommendations

These are recommended future features, beyond `improvement.md` or deferred from it. Each feature lists its purpose, expected benefit, feasibility, requirements on each side, complexity and suggested priority.

Each entry is laid out as follows:

- The first line gives the **purpose** and the **benefit**.
- **Tier** says what the feature needs:
  - **App only**: nothing beyond an app change.
  - **App + Backend**: also needs new or changed backend endpoints.
  - **App + Firmware**: also needs a firmware change on the device.
  - **Investigate first**: needs research before committing to it.
- **Feasibility** is a short assessment of whether it can be built with the current hardware and stack.
- **Hardware, Firmware, Backend** say what each layer needs; *none* means nothing is required there.
- **Complexity** is S, M or L.
- **Priority** is P1 (do first) to P3.

---

### 1. On-device trip and DTC history download over BLE (firmware log export)

The firmware already logs to the SD card. Exporting those logs gives trips and readings that were recorded while the phone was not connected, which closes the §14 gap.

- **Tier:** App + Firmware
- **Feasibility:** Feasible. The SD card and logger exist. The work is a chunked BLE transfer protocol with CRC.
- **Hardware:** a microSD card.
- **Firmware:** `LOG?` / `LOGGET <file> <offset>` commands with resumable chunks.
- **Backend:** optional raw-upload endpoint.
- **Complexity:** L
- **Priority:** P1

### 2. GNSS track for trips

Use the device's `LAT`, `LNG` and `SPD` readings, or a v2 `GPS?` command, to give trips a route, more accurate distance, and location context for faults. It is gated by user consent.

- **Tier:** App + Firmware
- **Feasibility:** Feasible. The device has GNSS and v1 commands already expose it.
- **Hardware:** the GNSS antenna must have sky view.
- **Firmware:** a combined `GPS?` command to cut the number of round-trips.
- **Backend:** a trip geometry field.
- **Complexity:** M
- **Priority:** P2

### 3. Manufacturer-specific profiles (enhanced PIDs and DIDs, module addressing)

Read odometer, transmission temperature, tyre pressure and ABS/SRS DTCs on supported makes.

- **Tier:** App + Backend
- **Feasibility:** Partially feasible. It needs licensed or reverse-engineered OEM data. The read-only UDS path in firmware v2 is the transport.
- **Hardware:** none.
- **Firmware:** widen the UDS header whitelist through a signed profile, without broad scanning.
- **Backend:** a profile catalog API keyed by VIN, WMI and model year.
- **Complexity:** L
- **Priority:** P2

### 4. Background monitoring and OS notifications

Alerts while the app is in the background, such as overheating or low battery.

- **Tier:** App only
- **Feasibility:** Feasible within OS limits (iOS background BLE restrictions).
- **Hardware:** none.
- **Firmware:** optional push-style alert characteristic.
- **Backend:** optional push service.
- **Complexity:** M
- **Priority:** P2

### 5. Authentication and multi-user ownership

Production security: per-user vehicles, and a bearer token used by every client that already supports one.

- **Tier:** App + Backend
- **Feasibility:** Feasible.
- **Hardware:** none.
- **Firmware:** none.
- **Backend:** JWT auth, ownership checks and rate limits. All current endpoints are public.
- **Complexity:** M
- **Priority:** P1

### 6. Consolidate the duplicate history and health views

One sessions view, one health view and one report action. This simplifies the UX and removes drift between local and remote views.

- **Tier:** App only
- **Feasibility:** Feasible. The consolidation plan is in `PROJECT_ANALYSIS.md §7`; it needs your approval to remove the old screens.
- **Hardware, Firmware, Backend:** none.
- **Complexity:** M
- **Priority:** P1

### 7. Mode 06 unit scaling (UASID table) and trend tracking

Show monitor values in engineering units and track them across sessions to catch early catalyst or misfire degradation.

- **Tier:** App only
- **Feasibility:** Feasible. SAE J1979 defines the table.
- **Hardware, Firmware:** none.
- **Backend:** a trend endpoint.
- **Complexity:** M
- **Priority:** P2

### 8. Battery and charging test workflow

A guided cranking-voltage capture during engine start, plus a charging test at idle and under load. This gives evidence-based battery condition indicators.

- **Tier:** App + Firmware
- **Feasibility:** Needs a fast firmware sampling mode (≥ 20 Hz ADC) for the cranking dip.
- **Hardware:** none.
- **Firmware:** a `VSAMPLE` burst command.
- **Backend:** battery analysis endpoint.
- **Complexity:** M
- **Priority:** P2

### 9. Firmware OTA update from the app

Ship firmware fixes without a USB connection.

- **Tier:** App + Firmware
- **Feasibility:** Feasible on ESP32 (OTA partitions), but `huge_app.csv` has no OTA slot, so the partition table must change. That is a breaking flash layout change and needs approval.
- **Hardware:** none.
- **Firmware:** OTA partitions plus a signed image check.
- **Backend:** firmware distribution.
- **Complexity:** L
- **Priority:** P3

### 10. Pre-purchase inspection report mode

A buyer-facing report with readiness monitors, "time and distance since codes cleared" warnings, permanent DTCs and VIN checks. Recently cleared codes are a classic red flag.

- **Tier:** App only
- **Feasibility:** Feasible now. The data already exists: PIDs 0131, 014E and 0130, plus Mode 0A.
- **Hardware, Firmware:** none.
- **Backend:** optional VIN decode or history.
- **Complexity:** S
- **Priority:** P1

### 11. Fuel economy analytics

Trip L/100 km from fuel rate or MAF, with idle cost.

- **Tier:** App only
- **Feasibility:** Feasible. The trip module already records fuel and estimates, clearly labelled.
- **Hardware, Firmware:** none.
- **Backend:** aggregation.
- **Complexity:** S
- **Priority:** P3

### 12. Localization framework (ARB) with English

The spec mentions Arabic and English; the app is currently Arabic-only with hard-coded strings.

- **Tier:** App only
- **Feasibility:** Feasible, but it is a broad refactor that touches every screen, so discuss it first (architectural change).
- **Hardware, Firmware, Backend:** none.
- **Complexity:** L
- **Priority:** P3
