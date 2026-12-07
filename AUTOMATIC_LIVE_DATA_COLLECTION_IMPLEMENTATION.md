# Automatic Live Data Collection — Implementation

**Scope:** `AUTOMATIC_LIVE_DATA_AND_ANOMALY_DETECTION.md` §2, §3, §4, §11, §12 and §13.
- Anomaly detection (§5–§10) is documented in `SENSOR_ANOMALY_DETECTION.md`.
- The backend contract is in `LIVE_DATA_MONITORING_BACKEND_REQUIREMENTS.md`.

**Date:** 2026-12-07. **Branch:** `feature/vehicle-health-platform`, not committed.

## Verification status

| Level | Result |
|---|---|
| `flutter analyze` | No issues |
| `flutter test` (full suite) | **691 passed, 0 failed**. 658 before this work; 33 new tests; 3 existing test files adjusted (§10). |
| Device, ECU, BLE | **Simulated.** Scripted firmware v2 and v1 replies (`_SimulatedEcu`, `_FakeBle`). |
| Phone, Freematics device, real vehicle, backend | **Not tested.** No APK or iOS build was produced in this session. |
| Firmware | **Not modified.** No change was needed, so `FIRMWARE_MODIFICATIONS.md` is untouched. |

## 1. Why live data depended on the screen (root cause)

Analysis of the code before the change:

1. **`_liveEnabled` was only set by `toggleLive(true)`.** That call came from two places:
   - the Live Data screen's switch or "بدء القراءة الحية" (Start live reading) button;
   - the Health screen's button.

   Nothing in the connection or monitoring lifecycle ever set it.
2. **The live poller was a separate `Timer.periodic` in `AppController` (`_liveTimer`).** It started and stopped with that toggle, independently of `VehicleMonitor`.
3. **A second sensor reader existed.** The first monitoring phase had added `_monitorSampleSensors` / `_readMonitorValuesV2`, driven by `VehicleMonitor.sensorTick`. It read a reduced PID set for alerts, and skipped its turn when `livePollingActive` was true.

   The result was **two collectors** with different PID lists and cadences. Alerts depended on which one was running, and the charts were empty until the screen was opened.

## 2. The fix: one collector, owned by the monitoring lifecycle

```
BLE connected ─▶ vehicle selected ─▶ VehicleMonitor running (per vehicle key)
                                           │
               _syncLiveCollection() ◀─────┤  (monitor / settings / connection changes)
                 starts when: monitor.running for the active vehicle
                              ∧ preference "جمع البيانات الحية تلقائياً" on
                              ∧ canDiagnose ∧ vehicle supported
                                           │
          VehicleMonitor.sensorTick (chained one-shot timer, adaptive period)
                                           │
                               AppController._liveTick()      ← the ONLY live reader
                  ┌──────────────┬─────────┴────────┬──────────────────┐
           PID discovery   tiered PID read   BATT (adapter)   ECU verification
                  └──────────────┴─────────┬────────┴──────────────────┘
                          _ingestLiveValues → LiveValue (history 300)
                                 _deriveCalculatedValues (boost)
                                           │
                                    _onLiveSample
          trip log · baseline · LiveAlertEvaluator · SensorAnomalyTracker
                                           │
                     NotificationCenter (single source of truth)
```

- **`VehicleMonitor.sensorTick → port.sampleSensors() → _liveTick()`** is the single collection path.
  - `_liveTimer`, `_liveRefreshInterval`/`V2`, `_monitorSampleSensors`, `_readMonitorValuesV2`, the `_monitor*Pids` constants and `VehicleMonitorPort.livePollingActive` were **replaced**, not duplicated.
  - Every behaviour they provided still exists in the single path: reading, charts, alert sampling, the BATT read, favourites priority and recording.
- **The Live Data screen is a view only.** It reads `controller.liveValues` and history; it starts nothing. Opening it shows what was already collected, including chart history from before it was opened.
- **`toggleLive(bool)` is kept** (used by the Health screen and by recording). It now sets the persisted preference `MonitoringPreferences.sensorMonitoring` and refreshes monitoring. `setAutoLiveCollection` is the screen's equivalent, and it works even while disconnected (the preference applies on the next connection).
- **Pausing is an explicit user choice** and survives restarts:
  - the Live Data screen switch;
  - Settings → "المراقبة والتنبيهات" (Monitoring & alerts) → "جمع البيانات الحية تلقائياً" (Collect live data automatically).

  While paused, the screen shows "الجمع التلقائي متوقف بطلبك" (Automatic collection paused at your request) with a "تشغيل الجمع التلقائي" (Turn on automatic collection) button.

### 2.1 Start conditions and ECU verification (spec §2)

- **Bluetooth alone is not vehicle communication.**
  - On firmware v2, the first tick runs PID discovery (`probeLiveCapabilities`, Mode 01 bitmaps). An empty result means no ECU communication: `ecuCommunicating = false` and the message "ستُعاد المحاولة تلقائياً" (will retry automatically). Discovery is **retried every 15 s**, for example when the ignition is turned on after connecting.
  - On every tick, ECU communication is inferred from **ECU values only**. The adapter's own `BATT` voltage does not count. Three ticks in a row with no ECU value set `ecuCommunicating = false`; the monitoring status and the Live Data screen show it ("ECU لا يرد" — ECU not responding).
- `monitoringStatus.ecuResponding` now also requires `ecuCommunicating != false`.
- Collection starts immediately (`monitor.collectNow()`) when the conditions become true. It does not wait for the first period.

### 2.2 Adaptive polling (spec §4)

The period comes from `AppController.liveRefreshInterval`, passed to `VehicleMonitor(sensorIntervalOf:)`. It is read again for every tick, so a change applies at the next one.

| Firmware / protocol | Foreground | Background |
|---|---|---|
| Legacy v1 (one PID per command) | 5 s | 10 s |
| v2, non-CAN (K-Line, J1850) | 4 s | 8 s |
| v2, CAN | 2 s | 5 s |

PID tiers per tick (v2):

| Tier | PIDs | Read |
|---|---|---|
| **Safety** (always fast) | `04` load, `05` coolant, `0C` rpm, `0D` speed, `42` control-module voltage, `5C` oil temp | every tick |
| Catalog fast | per `PidCatalog` | every tick |
| Medium, plus **promoted** slow PIDs needed by anomaly rules | `2F` fuel level, `0A` fuel pressure, `23` rail pressure, `33` barometric, `46` ambient | every 3rd tick |
| Slow | rest of catalog | every 10th tick |
| Once | static PIDs | first tick |
| Favourites | user-starred | at least every 2nd tick |
| `BATT` (adapter) | — | every 2nd tick |

- **Unsupported PIDs are never requested.** Only PIDs in the discovered bitmap are read.
- **Declared-but-silent PIDs are backed off.** After 5 consecutive misses, a PID is paused for 5 min, then 10, then up to 30 min. Any reply restores it immediately. The screen lists paused PIDs (`livePausedPids`).
- All collection commands use **`CommandPriority.low`** in the existing BLE queue, so user commands and the 60 s DTC scan go first.

### 2.3 Measured, calculated and estimated values (spec §3)

| `LiveValue.source` | Meaning | Badge |
|---|---|---|
| `ecu` | Measured: Mode 01 reply from the vehicle | (default) |
| `adapter` | Measured by the device (`BATT`) | جهاز (device) |
| `calculated` | Derived from measured values in the same cycle. Currently only `boost_kpa` = MAP − barometric. | محسوب (calculated) |

- **No estimated values are produced.** A fuel-consumption estimate from MAF needs the fuel type and an AFR. The PID catalog has no fuel-type PID, so it would be fabricated.
- Calculated values are **not** fed into alert rules or the baseline.

### 2.4 Coexistence with the 60-second DTC scan (spec §11)

- Both run from `VehicleMonitor` on **separate chained one-shot timers**, and both go through the existing priority queue.
- `_liveTick` skips its turn while a user operation, comprehensive scan, health scan or other exclusive operation is active. `VehicleMonitor` defers the tick with `busyRetry`.
- `_quickVehicleRead` no longer treats continuous collection as "busy". Otherwise continuous collection would block every user read; the queue priority already arbitrates.
- A tick that started while the vehicle changed discards its result (`_vehicleDetails?.id != activeId`).

## 3. Connection lifecycle (spec §12)

| Event | Behaviour |
|---|---|
| BLE disconnect, VIN mismatch, vehicle change | `_stopLive()` keeps the last values (shown as stale), clears discovery, resets the evaluator and "potential" anomalies, flushes the baseline and health readings, and stops recording. |
| Reconnect / conditions true again | `_syncLiveCollection()` resets counters and back-off state and re-arms recovery tracking for unresolved conditions (`markActive`). Recovery must then be proved by fresh readings, never assumed. Collection starts immediately. |
| Switch vehicle | Readings, anomaly history (`sensor_anomalies_v1.<vehicle>`), notifications and thresholds are per vehicle key. Collection restarts for the new key only. |
| Stale readings | A value older than 12 s (`liveStaleAfter`) has the status `stale`. `_fresh()` returns null for it, so stale values never trigger new alerts. |
| App to background | Background intervals (§2.2). The Android foreground service from the monitoring phase keeps the process alive. |

## 4. Live Data screen (spec §13)

- No Start button in the normal flow. Collection is automatic.
  - The app-bar switch reflects and changes the persisted preference.
  - The status strip shows "جمع تلقائي كل ~N ث" (automatic collection every ~N s).
  - The shared `MonitoringStatusStrip` is shown at the top.
- **Per-sensor status chip** with an icon and an Arabic label, so it is never colour alone:
  - طبيعي (normal), قيد المراقبة (monitoring), تذبذب غير طبيعي (abnormal fluctuation), أقل من المتوقع (below expected), أعلى من المتوقع (above expected), تحذير (warning), حرج (critical);
  - بيانات غير كافية (insufficient data), غير متاح (unavailable), قديم (stale).
  - The card border follows the status colour.
- **Sensor sheet:**
  - status;
  - open anomaly cards with current, min / max / average, deviation, duration, operating condition, related DTCs and range source;
  - a disclaimer that an abnormal reading does not necessarily mean the sensor itself is faulty;
  - a "عرض التنبيه" (show alert) button that opens the linked notification;
  - recent anomaly history;
  - "النطاق المتوقع" (Expected range), each range labelled with its source (user / manufacturer / AI-suggested / this vehicle's baseline / generic);
  - the existing chart.
- A note explains standard sensors the vehicle does not report and PIDs paused for not responding.

## 5. Performance and battery

- **One timer per concern.** A regression test checks that a direct tick while a timer is pending leaves no orphan timer (§10). This also fixed a real leak: `sensorTick` / `dtcTick` dropped the pending timer reference without cancelling it.
- `_liveTick` notifies listeners once per tick. Monitoring-status notifications fire only when the status signature changes.
- Memory is bounded:
  - 300 history points per value (10 min at 2 s);
  - ≤ 100 anomaly episodes per vehicle (open episodes are never evicted);
  - potential state is cleared on reconnect.
- **Nothing per reading goes to the backend.** Baseline aggregates use the existing paths. Anomaly episodes are sent on events and at most once per minute while open.

## 6. Security

- Vehicle isolation:
  - every anomaly and notification carries the vehicle key;
  - remote anomaly records for another vehicle are dropped;
  - backend bodies must match the path vehicle (`_requirePayloadVehicle`).
- Gemini is never called by the app. AI reference values come from the backend (LM3 / VM8 `aiSuggested`) and are clamped on the phone before use (`SENSOR_ANOMALY_DETECTION.md` §4).
- No VIN or user identity is sent in the AI reference request body.

## 7. Background limitations (OS)

- **Android:** collection continues in the background only while the `connectedDevice` foreground service runs. That depends on the "background monitoring" preference and OS permissions. OEM battery savers can still kill it. **Not verified on a device.**
- **iOS:** BLE background execution for this use is not implemented. The status reports "background monitoring unavailable" and collection pauses when the app is suspended.

## 8. Files

**New:**
- `lib/models/sensor_anomaly.dart`
- `lib/services/sensor_anomaly_tracker.dart`
- `lib/services/sensor_reference.dart`
- `test/sensor_anomaly_test.dart`
- `test/automatic_live_data_test.dart`
- this document, `SENSOR_ANOMALY_DETECTION.md`, `LIVE_DATA_MONITORING_BACKEND_REQUIREMENTS.md`

**Modified:**

| File | Change |
|---|---|
| `lib/controllers/app_controller.dart` | Single collector `_liveTick`; adaptive `liveRefreshInterval`; safety / promoted tiers; PID back-off; discovery retry; ECU verification; calculated `boost_kpa`; `_onLiveSample` → tracker; `anomalyTracker`; outbox kind `sensorAnomaly` |
| `lib/controllers/app_controller_monitoring.dart` | `_syncLiveCollection`; `autoLiveCollection` / `setAutoLiveCollection`; `sensorStatus` / `sensorAnomalies` / `sensorReferenceRanges` / `notificationForAnomaly`; drift check; remote anomaly fetch; AI reference fetch; duplicate sampler removed |
| `lib/services/vehicle_monitor.dart` | `sensorIntervalOf`; `collectNow`; `livePollingActive` removed from the port; ticks cancel any pending timer |
| `lib/services/local_alert_rules.dart` | New rules, frozen detection, anomaly details, drift detection, AI clamps, DTC ↔ sensor related keys (see `SENSOR_ANOMALY_DETECTION.md`) |
| `lib/services/notification_center.dart` | `related-condition-active` suppression |
| `lib/services/dtc_classifier.dart` | `kDtcSensorConditions`, `dtcConditionKeysFor`, `relatedDtcsFor` |
| `lib/services/monitoring_settings.dart` | AI reference storage; `update()` synchronous once loaded |
| `lib/services/health_backend_api.dart` | `upsertSensorAnomaly`, `getSensorAnomalies`, `suggestSensorReference` (insertions only) |
| `lib/data/pending_submission_queue.dart` | kind `sensorAnomaly` (insertion only) |
| `lib/models/monitoring.dart` | `ThresholdSource`; `effectiveThresholds(..., ai:)` |
| `lib/models/vehicle_notification.dart` | `anomaly`, `relatedConditionKeys` (old stored data still loads) |
| `lib/models/live_value.dart` | history 300; `calculated` source |
| `lib/screens/live_data_screen.dart` | Automatic state; status chips; anomaly sections; reference ranges |
| `lib/screens/monitoring_settings_screen.dart` | Preference renamed "جمع البيانات الحية تلقائياً" |

**Reused (not duplicated):**
- `BleObdService` priority queue
- `DiagnosticScanService.probeLiveCapabilities` / `readLiveValues`
- `PidCatalog`
- `VehicleMonitor`
- `LiveAlertEvaluator`
- `NotificationCenter` + `AlertDispatcher` + system notifier
- `BaselineController`
- `OperatingConditionClassifier`
- `PendingSubmissionQueue`
- `HealthBackendApi`
- `MonitoringSettings`
- `TripLog`

## 9. Acceptance criteria (spec §16, collection part)

| Criterion | Evidence |
|---|---|
| Starts automatically after connection, without the screen | `automatic_live_data_test`: "collection starts by itself after ECU communication, no screen" |
| Bluetooth alone is not enough | "Bluetooth alone is not vehicle communication" |
| Data appears immediately; charts contain earlier readings | `automatic_live_data_test`: with no screen mounted, values and ≥ 5 history points per sensor are already in the controller. The screen only renders `controller.liveValues` and its history and owns no collection state. |
| Continues on other screens | Collection has no screen dependency (same test). `live_data_screen_test` drives the ticks through `controller.monitor`, not through the screen. |
| DTC scan and live data coexist | "continuous collection never makes user reads 'busy'"; shared queue; `vehicle_monitor_test` cadence tests |
| Resumes after reconnection | "reconnection revalidates: an unresolved condition can recover" |
| Vehicle switching isolation | "switching vehicles isolates readings and anomalies" |
| No duplicate timers | `vehicle_monitor_test`: "adaptive interval and immediate collection without a second timer", "a direct tick while a timer is pending leaves no orphan timer" |
| Unsupported / silent PIDs | "declared-but-silent PIDs are backed off, others keep flowing" |
| User pause respected | "user pause is respected; resume collects immediately" |

## 10. Existing tests adjusted (behaviour intentionally changed)

| File | Change | Why |
|---|---|---|
| `test/vehicle_monitor_test.dart` | The fake port lost `livePollingActive`. The cadence test was renamed and its "skip while the screen polls" half removed. | There is no second poller to skip for any more. |
| `test/app_controller_monitoring_test.dart` | The fake device answers ECU requests (`OBD 0100` bitmap and Mode 01 values). The sensor test now expects `liveEnabled == true` after connecting. | Collection now starts automatically and requires real ECU communication. |
| `test/live_data_screen_test.dart` | The helper no longer taps "بدء القراءة الحية"; it asserts that no Start button or "stopped" state is shown. One new widget test was added. | Spec §2: no manual start. |

## 11. Remaining limitations

- No physical testing (phone, device, vehicle, backend).
- Real BLE throughput at a 2 s CAN cadence with 10–20 PIDs per batch has not been measured.
- The background cadence is unverified under Android Doze and OEM savers.
- Legacy v1 firmware reads a fixed small set (rpm, speed, coolant, BATT). Discovery-based tiers are v2 only, as before.
- The backend endpoints LM1–LM3 and the VM8 / VM3 field additions do not exist yet. The app degrades to local-only history and generic ranges.
