# Sensor Anomaly Detection

**Scope:** `AUTOMATIC_LIVE_DATA_AND_ANOMALY_DETECTION.md` §5–§11.
- Collection: `AUTOMATIC_LIVE_DATA_COLLECTION_IMPLEMENTATION.md`.
- Backend contract: `LIVE_DATA_MONITORING_BACKEND_REQUIREMENTS.md`.
- The rules that already existed before this work are documented in `VEHICLE_MONITORING_IMPLEMENTATION.md` §4.2 and are **not repeated** here. This document covers what was added and how it all fits together.

**Date:** 2026-12-07.

**Verification:**
- Unit and simulation tests only (`test/sensor_anomaly_test.dart`: 21 tests; `test/automatic_live_data_test.dart`: 9 tests).
- **No real vehicle data was used. All thresholds below are conservative generic values, not manufacturer specifications.**

## 1. Pipeline

```
LiveSample (one tick, measured values only)
   │
   ▼
LiveAlertEvaluator.evaluateDetailed(vehicleId, sample, baseline)    lib/services/local_alert_rules.dart
   ├─ plausibility filter (physical range, max step in 15 s) ─▶ data_quality:<key>
   ├─ operating condition (OperatingConditionClassifier)
   ├─ rule steps with consecutive-sample confirmation + hysteresis
   ├─ frozen-value watch, local baseline z-score
   └─▶ LiveAlertEvaluation { candidates, recovered, potential, activeConditions, operatingCondition }
   │
   ▼
SensorAnomalyTracker.ingest(...)                                    lib/services/sensor_anomaly_tracker.dart
   ├─ episode per condition: confirmed → persistent → escalated → recovered
   ├─ enrich candidates: anomalyId, relatedDtcs (active codes mapped to the condition)
   └─ onSync(record) ─▶ outbox `sensorAnomaly` ─▶ LM1 (events, ≤ 1/min while open)
   │
   ▼
NotificationCenter.postAll(candidates)   ← the existing, single notification service
   ├─ dedupe / cooldown / rate limit / condition-active / related-condition-active
   └─ AlertDispatcher → OS notification (sound for critical), banner, history, VM3
```

Recovery goes through `NotificationCenter.resolveCondition`, which already existed. Every five minutes, `detectBaselineDrift` compares current aggregates with the frozen baseline reference (§3.3).

## 2. Anomaly types (spec §5.1)

| Spec type | `SensorAnomalyType` | Where detected |
|---|---|---|
| Above / below the expected range | `aboveRange` / `belowRange` | Threshold rules: coolant, oil, voltage, fuel, rpm, trims, thermostat |
| Excessive fluctuation, unstable behaviour | `fluctuation` | Voltage fluctuation, unstable idle, unstable fuel pressure |
| Sudden increase / decrease, rate of change | `rapidIncrease` / `rapidDecrease` | Coolant rising fast, abnormal fuel drop. The plausibility filter rejects physically impossible steps. |
| Persistent abnormal | status `persistent` | Tracker: still abnormal after 5 min |
| Inconsistent relationship between sensors | `relationship` | MAF ≈ 0 while the engine runs |
| Invalid values | `invalid` | Coolant stuck at −40 °C; out-of-physical-range readings (`data_quality:*`) |
| Frozen value | `frozen` | §3.2 |
| Deviation from history / this vehicle's baseline | `baselineDeviation` | Local baseline z-score for the same operating condition (existing) |
| Gradual degradation | `gradualChange` | §3.3 drift against the frozen reference |

## 3. New rules

The generic values below are deliberately conservative. Every rule:
- needs the value to be **reported by the vehicle**; there is no default or fabricated input;
- needs the stated number of consecutive confirming samples;
- clears only past its hysteresis exit value.

| Condition key | Rule | Trigger | Exit (hysteresis) | Samples | Severity |
|---|---|---|---|---|---|
| `thermostat` | Engine never reaches operating temperature | running ≥ 15 min, coolant < 70 °C, ambient > −15 °C (or unknown) | coolant ≥ 75 °C | 3 | low |
| `fuel_trim_lean` | Lean (long-term trim) | max LTFT (bank 1/2) ≥ +15 % | < +10 % | 5 | medium |
| `fuel_trim_lean` | Lean, severe | LTFT + STFT ≥ +25 % | < +15 % | 5 | high |
| `fuel_trim_rich` | Rich | min LTFT ≤ −15 % | > −10 % | 5 | medium |
| `fuel_trim_rich` | Rich, severe | LTFT + STFT ≤ −25 % | > −15 % | 5 | high |
| `maf_relation` | MAF / rpm inconsistency | rpm ≥ 600 and MAF ≤ 0.5 g/s | MAF > 1.5 g/s | 3 | medium |
| `fuel_pressure_unstable` | Unstable fuel pressure | warm idle (coolant ≥ 70, speed 0), coefficient of variation ≥ 0.25 over 60 s with ≥ 8 samples | CV < 0.10 | window | low |
| `frozen:<key>` | Frozen value | §3.2 | value changes | — | low |
| `drift:<group>` | Gradual change | §3.3 | shift < 2.5 σ at the next 5-min check | — | low |

### 3.1 Operating-condition awareness (spec §6)

- **Fuel trims are evaluated only when the engine is warm (coolant ≥ 70 °C) and at idle or steady cruise.** Trims during warm-up, acceleration or deceleration are normal transients and are ignored. The test "trims are ignored cold, while accelerating or decelerating" covers this.
- **Thermostat** waits for 15 min of running and ignores extreme cold.
- **Fuel pressure stability** is judged only at a warm, stationary idle.
- **Anomaly details** record the operating condition label, so the user and the AI assistant see the context ("خمول" (idle), "قيادة ثابتة" (steady driving), "تسخين" (warm-up), …).
- **Existing rules keep their own gating:**
  - voltage by rpm;
  - coolant rise by the window floor;
  - idle rules by speed 0.

### 3.2 Frozen values

- **Watched keys:** MAF, MAP, throttle, engine load, STFT, O2 B1S1 (`kFrozenWatchKeys`).
- **Flagged** when the value is *exactly* constant for ≥ 90 s while rpm varied by ≥ 600 rpm in the same period. Steady cruising does not trigger it.
- Reported once per episode (`sensor:frozen:<key>`). It clears as soon as the value moves.
- It is linked to the MAF / MAP DTCs (`P0100–P0103`, `P0105–P0108`), so the two never ring twice.

### 3.3 Gradual change against this vehicle's baseline

`detectBaselineDrift` runs every 5 minutes of collection, never per sample.

- **Reference:** `BaselineController.lastSubmittedReference`. These are the aggregates the user submitted, *frozen* at submission time, so a slow drift cannot "teach" the baseline that it is normal.
- **Minimum data:** ≥ 2 distinct reference days, and ≥ 100 samples on **both** sides (reference and current) in the same `sensor | operating condition | ambient band` group. Groups with σ = 0 are skipped.
- **Trigger:** |current mean − reference mean| ≥ 2.5 × reference σ.
- **Result:** a `low` `baselineDeviation` notification and a `gradualChange` episode. It recovers at the next check where the group no longer shifts by ≥ 2.5 σ. There is no separate hysteresis band; the 5-minute check spacing and the 100-sample means already smooth it.
- The test "never judges on insufficient data" covers the minimum-data rule.

## 4. Threshold sources and precedence (spec §6)

```
user (VM9 / settings)  >  manufacturer (VM8, documented source only)  >  AI-suggested (LM3 / VM8 aiSuggested)  >  generic defaults
```

- `ThresholdSource { defaults, ai, server, user }` is shown to the user as generic / مقترح بالذكاء الاصطناعي (AI-suggested) / الشركة المصنّعة (manufacturer) / المستخدم (user). Every anomaly carries `rangeSource`, and every reference range carries its source label.
- **No manufacturer value is invented.** "Manufacturer" means only what the backend returns in `manufacturerThresholds` with a documented source.
- **AI values (Gemini on the server, never in the app)** are validated by the server and then **clamped on the phone** (`AlertThresholds.fromAiSuggestion`):
  - they may make alerts earlier within the allowed ranges;
  - they can only make safety alerts later by a small margin: coolant +5/+6/+5 °C, oil +5 °C, high voltage +0.3 V, charging −0.4 V, resting −0.3/−0.5 V;
  - fuel thresholds from AI are ignored.

  The test "cannot relax critical safety limits or touch fuel settings" covers this.
- AI reference data is requested **only** when there are no manufacturer thresholds, at most once per 30 days per vehicle. It is stored per vehicle (`monitoring.ai_reference`) for comparison.

**Reference ranges shown in the sensor sheet** (`sensor_reference.dart`) come from:
- the effective thresholds: coolant normal max = warn, oil = high, voltage running = [charging low, high], resting ≥ low, fuel ≥ low, rpm ≤ over-rev;
- generic fuel trims ±10 %;
- AI ranges (`source = ai`; inverted or empty ranges are rejected);
- this vehicle's baseline mean ± 2σ (≥ 30 samples).

Each range carries its source, condition and confidence.

## 5. Lifecycle (spec §9)

| Status | Meaning | Entered when |
|---|---|---|
| `normal` | No open episode | default |
| `potential` | Abnormal but not yet confirmed. **No notification.** Shown as "قيد المراقبة" (being monitored). | A rule step is abnormal, but has fewer than the required consecutive samples |
| `confirmed` | An episode starts; one notification | Required consecutive samples reached |
| `persistent` | Still abnormal | ≥ 5 min after confirmation |
| `escalated` | Severity rose (e.g. coolant high → critical) | A stronger rule of the same condition key confirms. One new notification; lower levels never repeat. |
| `recovered` | The condition cleared | The condition key leaves `activeConditions` (hysteresis exit reached on fresh readings). The notification is resolved with a note. |

- **One record per episode, not per reading.** Readings during the episode update min / max / average / count. Readings from the potential phase are not counted.
- **History:** ≤ 100 records per vehicle, persisted (`sensor_anomalies_v1.<vehicle>`). Open records are never evicted.
- Remote records (LM2) from other devices are merged by id and shown as recovered on this phone.

## 6. False-alert prevention (spec §9)

| Mechanism | Implementation |
|---|---|
| Validation | Plausibility filter: physical range plus maximum step in 15 s. An implausible jump (e.g. 90 → 124 °C between two ticks) is held back for one sample before it can count. Out-of-range values become `data_quality:<key>` (low) and never feed other rules. |
| Minimum data | Consecutive samples per rule (3, trims 5); windows with minimum counts (fuel pressure ≥ 8, drift ≥ 100 plus 2 days, baseline items ≥ 30) |
| Debouncing / persistence | Potential phase before confirmation; persistent after 5 min instead of repeat alerts |
| Hysteresis | Separate exit thresholds for every rule (table §3 and the existing rules) |
| Operating condition | Rules gated by warm engine / idle / cruise / running time (§3.1) |
| Stale data | Values older than 12 s are not evaluated; reconnection resets potential state |
| Cooldown / rate limit / dedupe | Existing `NotificationCenter`: per-condition cooldowns, non-critical rate cap, `condition-active` suppression |
| Duplicate across DTC and sensor | `relatedConditionKeys` plus `related-condition-active` suppression (§7) |
| Escalation only | Same condition key: only a higher severity posts again |
| Recovery | Confirmed by fresh readings past the exit value. Never assumed on reconnect: `markActive` re-arms tracking of unresolved conditions. |

## 7. DTC correlation and duplicate prevention (spec §11)

`kDtcSensorConditions` in `lib/services/dtc_classifier.dart`:

| DTC | Sensor condition keys |
|---|---|
| P0217 | `coolant`, `coolant_rise` |
| P0116–P0118 | `coolant_sensor` |
| P0128 | `thermostat` |
| P0562 | `charging_low`, `battery_resting` |
| P0563 | `voltage_high` |
| P0171, P0174 | `fuel_trim_lean` |
| P0172, P0175 | `fuel_trim_rich` |
| P0100–P0103 | `maf_relation`, `frozen:maf_gps` |
| P0105–P0108 | `frozen:map_kpa`, and `map_relation` (reserved; no MAP relationship rule emits it yet) |
| P0087 | `fuel_pressure`, `fuel_pressure_unstable` |
| P0088 | `fuel_pressure_unstable` |
| P0507 | `idle_high` |
| P0300 | `idle_unstable` |

- **Sensor alerts carry `relatedConditionKeys = dtc:<code>`.** DTC alerts (60 s scan and status changes) carry the sensor keys.
- If an unresolved alert of **equal or higher severity** exists for a related key on the same vehicle, the new one is suppressed (`related-condition-active`). A stronger alert still passes.
- Anomaly records list the active related DTCs and the latest scan id. The anomaly sheet shows them.
- The tests "a DTC for the same condition does not ring twice" and "equivalence map is consistent both ways" cover this.

## 8. Notification integration (spec §8)

- **Single source of truth:** anomaly alerts are ordinary `VehicleNotification`s posted to the existing `NotificationCenter`. There is no second notification system.
- **Added optional fields:**
  - `anomaly` (`SensorAnomalyDetails`: expected range, previous value, baseline value, deviation, operating condition, related DTCs, anomaly id, range source);
  - `relatedConditionKeys`.

  Stored notifications from before the change still load.
- **Severity classification:**

| Severity | Examples |
|---|---|
| critical | Coolant / oil critical |
| high | Coolant high or rising fast, charging low, voltage high, severe trims, fuel pressure zero, over-rev |
| medium | Coolant warn, lean / rich trims, MAF relation, unstable / high idle, voltage fluctuation |
| low | Thermostat, unstable fuel pressure, frozen values, drift, implausible data |

  Critical alerts use the existing audible, sticky path (`AlertDispatcher`). The severity filter and type toggles in Monitoring settings apply.
- **Live Data screen links:** a sensor's open anomaly → "عرض التنبيه" (show alert) opens the related notification (`notificationForAnomaly`).

## 9. Data sent to the backend

- **Episodes only** (LM1): on confirm / escalate / persistent / recover, plus ≤ 1 update per minute while open. They go through the outbox, where the same id replaces the pending payload.
- **Never individual readings.** A healthy vehicle sends nothing for anomalies.
- Remote history (LM2) once per vehicle per session. AI reference (LM3) ≤ once per 30 days.

## 10. Test coverage (spec §16, anomaly part)

| Criterion | Test |
|---|---|
| High / low readings | Existing coolant / voltage / fuel tests; "lean fuel trims…", "rich trims are detected symmetrically" |
| Persistent fluctuation | "unstable fuel pressure at warm idle"; existing voltage / idle fluctuation tests |
| Baseline deviation, gradual change | "flags a sustained mean shift with enough data"; existing baseline tests |
| Normal fluctuations ignored | "trims are ignored cold, while accelerating or decelerating"; "a frozen value while rpm changes is flagged, steady rpm is not" |
| Invalid readings not misleading | Plausibility hold-back; existing implausible-data tests |
| Unsupported sensors | "declared-but-silent PIDs are backed off…"; status `unavailable` |
| Critical without delay | Coolant critical within 3 ticks after the plausibility check ("anomaly → one notification via the existing center, then recovery") |
| Existing service used; no duplicates | "a DTC for the same condition does not ring twice"; "sensor critical active → equivalent DTC alert is suppressed" |
| Escalation and recovery | "one record per episode: confirm → persist → escalate → recover" |
| Correct vehicle and sensor | "switching vehicles isolates readings and anomalies" |
| Thresholds and sources | "precedence: user > manufacturer > ai > generic"; "thresholds, generic trims, AI and baseline"; "invalid AI ranges are rejected" |

## 11. Limitations

- All rule thresholds are generic and conservative. They were **not calibrated on real vehicles**. Manufacturer values depend on the backend providing documented data.
- AI-suggested ranges depend on the backend endpoint LM3, which does not exist yet. Until it does, the generic values apply.
- Relationship checks cover MAF/rpm only. MAP/throttle and O2 response checks would need per-engine data, so they were not added.
- Fuel-trim rules assume the vehicle reports LTFT. Vehicles that only report STFT get no trim alerts (no fabricated LTFT).
- `relatedDtcs` uses the codes from the latest scan. A code that appears later is linked to the next episode, not to the current one.
