# Automatic Vehicle Monitoring, Smart Alerts and Vehicle Image Customization — Implementation

**Requirement:** `AUTOMATIC_VEHICLE_MONITORING_AND_SMART_ALERTS.md`
**Backend contract:** `VEHICLE_MONITORING_BACKEND_REQUIREMENTS.md`
**Date:** 2026-12-06

## Verification status

**Verified:**
- `flutter analyze` reports no issues.
- `flutter test` passed **658 tests, 0 failed** (579 existing, all unchanged and passing, plus 79 new).
- The device, the ECU, the backend, notifications, the camera and the gallery are all **simulated** in the tests.

**Not verified:**
- **Nothing here has been run on a phone, the Freematics ONE+ device, a vehicle or the deployed backend.**
- No Android APK or iOS build was produced in this session.
- The new native configuration (Gradle desugaring, manifest service, AppDelegate) is therefore **unverified**.

See §14 (limitations) and §15 (manual test plan).

**Firmware:** no firmware change was needed, so `FIRMWARE_MODIFICATIONS.md` is unchanged. Everything uses commands the firmware already supports:
- v2: `OBD`/`OBDH 03/07/0A`, `OBD 01xx`, `BATT`, `PROTO?`, `STAT?`.
- legacy: `03`, `DTCS?`, `01xx`, `BATT`.

---

## 1. What already existed and was reused (not duplicated)

| Existing component | How it is reused |
|---|---|
| `DiagnosticScanService.readDtcsQuick` | The automatic 60-second scan. It now accepts an optional `priority` (default unchanged) so background scans run at `CommandPriority.low`. |
| `DiagnosticScanService.readLiveValues` / `probeLiveCapabilities` | Background sampling of critical sensors (only PIDs the vehicle declares). |
| `BleObdService` priority command queue | All monitor commands are serialized with user commands. Nothing bypasses the queue. |
| `AppController._ingestLiveValues` / `_onLiveSample` | The single live-data pipeline. Monitor samples feed the same alerts, trips, baseline, odometer and dashboard values as the Live Data screen. |
| `AppController._persistDtcScan` / `HealthRecordRepository` | Recording automatic sessions in vehicle health history (with odometer). New and recurring alerts come from the existing `_postDtcScanAlerts`. |
| `LocalAlertRules` / `LiveAlertEvaluator` | Extended in place: new rules, recovery, per-vehicle thresholds. The existing contract ("emits while the condition holds, the center dedupes") is kept. All 24 existing rule tests pass unchanged. |
| `NotificationCenter` | Extended in place: condition escalation, recovery, acknowledgement, event streams. The 22 existing tests pass unchanged. |
| `NotificationsScreen`, `NotificationBellButton`, `openNotificationLink` | Improved in place (filters, details, critical panel). Fault/sensor deep links reuse `openNotificationLink`. |
| `PendingSubmissionQueue` (outbox) | Every new backend write: scans, alerts, notification state, preferences, thresholds, images. |
| `HealthBackendApi` | New endpoints added to the same client (envelope, retries, idempotency, `vehicle:` path guard). |
| `HealthAnalysisEngine` code→system mapping | Moved verbatim to `dtc_classifier.dart` and delegated to, so local alert classification and health scoring share one rule. The health engine's behaviour is unchanged. |
| `BaselineController.preliminary` | Local "deviation from this vehicle's baseline" alerts (z-score under the same operating condition). |
| `VehicleImageService` (Wikimedia lookup) | Still provides the default image. One shared instance now serves all cards, so lookups are cached app-wide. |

## 2. Architecture

```
            ┌──────────────── AppController (state hub) ────────────────┐
            │  app_controller_monitoring.dart (part / extension)        │
 BLE  ◄─────┤   _ControllerMonitorPort ◄── VehicleMonitor (timers)      │
 queue      │     • readDtcs()  → DiagnosticScanService.readDtcsQuick   │
            │     • sampleSensors() → readLiveValues → _ingestLiveValues│
            │     • onDtcChange() → local alerts → _persistDtcScan →    │
            │                       outbox(scan) → /api/analyze/dtc     │
            │                                                           │
            │  _onLiveSample → LiveAlertEvaluator.evaluateDetailed      │
            │          candidates ─► NotificationCenter.postAll         │
            │          recovered  ─► NotificationCenter.resolveCondition│
            │                                                           │
            │  NotificationCenter.posted ─► AlertDispatcher ─► SystemNotifier (OS)
            │                         └──► outbox(notification)          │
            │  NotificationCenter.changed ─► cancel OS notif / outbox(state)
            │  BackgroundMonitorHost (Android foreground service)       │
            │  VehicleImageRepository ─► files + outbox(vehicleImage)   │
            └───────────────────────────────────────────────────────────┘
```

**SOLID and separation of concerns.** Each new service is a small class behind an interface, injected into `AppController` so tests use fakes:

| Service | Responsibility |
|---|---|
| `VehicleMonitor` | Scheduling only |
| `AlertDispatcher` | Delivery only |
| `SystemNotifier` | OS notifications |
| `BackgroundMonitorHost` | Background execution |
| `MonitoringSettings` | Persistence |
| `VehicleImageRepository` | Image storage and sync |

The controller's private helpers are reached only through `_ControllerMonitorPort` (a `part` file), so the 4,900-line controller grew by about 100 lines (4,944 → 5,048).

## 3. Automatic diagnostic scanning (spec §1)

**Files:** `lib/services/vehicle_monitor.dart`, `lib/services/dtc_change_detector.dart`, `lib/controllers/app_controller_monitoring.dart`.

| Requirement | Implementation |
|---|---|
| Scan every 60 s while connected and communicating | `VehicleMonitor` schedules **chained one-shot timers**. The first scan runs 15 s after monitoring starts (BLE settles), then every 60 s start-to-start. |
| Confirmed, pending, permanent | Firmware v2 reads modes `03`, `07`, `0A` (with ECU attribution). Legacy firmware reads `03` (then `DTCS?`), which yields stored codes only; this is documented as a limitation. |
| New, recurring, status changes | `diffDtcSnapshots` returns `appeared`, `resolved` and `statusChanges` (escalations: pending → confirmed → permanent). Recurring faults are detected by the existing `_postDtcScanAlerts`, which compares with health-history records. |
| Correct vehicle | Results are attributed to `vehicle:<id>`. A read is **discarded** if the vehicle changed, disconnected or the VIN stopped matching during the read. Snapshots are stored per vehicle. |
| Date, time, odometer | The session `startedAt`/`completedAt` and `odometerKm` (latest real reading: ECU PID A6 or manual, never estimated) are stored, and odometer is also attached to each alert. |
| Save to health history via the backend | `_persistDtcScan` saves locally (existing), then `_enqueueScanSubmission` sends the session through the outbox to the existing `POST /health/vehicles/{v}/scans`, with retries. |
| No duplicates for unchanged faults | A session is written **only when the snapshot changes**. Every persisted scan (manual, comprehensive, first-connection, automatic) also updates the snapshot, so an automatic scan never re-records what another path just saved. The snapshot survives restarts (`MonitoringSettings`). |
| Suspend when communication is unavailable | `monitorableVehicle` is null when Bluetooth is disconnected, there is no registered vehicle, the vehicle is unsupported, the VIN mismatches, or `STAT?` reports that the ECU is not responding or is in standby. Timers stop. |
| Resume | `_refreshMonitoring()` runs on connection status changes, device info changes (ECU link), vehicle changes, preference changes and app resume. |
| No overlapping scans | A new scan is scheduled only after the previous one finishes, and an `_dtcInFlight` guard covers the gap. Repeated `refresh()` never creates a second timer (tested with a 90 s read). |
| No interference with BLE or live data | Commands use low priority in the BLE queue. The cycle is deferred by 5 s while a comprehensive scan, manual command, quick read or detection action runs. Live polling continues. |

After a change, the flow is:
1. Local critical alerts, **before anything else**.
2. Status-change alerts.
3. Resolve sticky alerts for cleared codes.
4. Update the visible fault list and persist the session.
5. Queue the session upload.
6. Request the detailed `/api/analyze/dtc` / Gemini analysis.

## 4. Smart alerts (spec §2)

### 4.1 Critical faults

`lib/services/dtc_classifier.dart` (`DtcAlertClassifier`) classifies codes **on the device**:

| Severity | Codes |
|---|---|
| Critical | `P0217` (engine over-temperature), `P0218` (transmission over-temperature), `P0524` (oil pressure too low) |
| High | Misfires `P03xx`; oil-pressure sensor `P0520–P0523`; fuel pressure `P0087/P0088`; system voltage `P0562/P0563`; crank/cam sensors `P0335/P0340`; `P0606`; `P0730`; `U0100/U0101/U0121/U0151`; airbag `B00xx`; wheel-speed `C0035–C0050` |
| Pending codes | One step lower (critical → high) |
| Unknown or manufacturer codes | Generic, by letter, with **no invented description** |

Each alert carries:
- the affected system;
- the code and severity;
- a description (SAE title when known);
- the recommended action;
- the odometer reading;
- a deep link (`NotificationLink.fault`) that opens `FaultDetailsScreen`.

The sound plays and the alert appears **without waiting** for the backend or Gemini. The backend result can only escalate the alert later.

### 4.2 Sensor rules

`LiveAlertEvaluator` (`lib/services/local_alert_rules.dart`) evaluates rules on every live sample. Samples come from:
- the Live Data screen (2 s on firmware v2, 5 s legacy);
- or the monitor's own sampling (5 s on v2, ~10 s legacy), when that screen is closed.

| Condition key | Rule | Enter | Exit (hysteresis) | Samples | Severity |
|---|---|---|---|---|---|
| `coolant` | above normal | ≥ 105 °C | < 101 °C | 3 | medium |
| `coolant` | high | ≥ 112 °C | < 108 °C | 3 | high |
| `coolant` | critical | ≥ 120 °C | < 116 °C | 2 | **critical** |
| `coolant_rise` | abnormal rise | +8 °C within 60 s, whole window ≥ 95 °C, still rising | rise < 2.7 °C | 3 | high |
| `coolant_sensor` | sensor fault | reads −40 °C while running | > −39 °C | 3 | medium |
| `battery_resting` | low resting | < 11.8 V, rpm 0/absent | ≥ 12.1 V at rest | 3 | medium |
| `battery_resting` | critical resting | < 11.0 V, rpm 0/absent | ≥ 11.3 V at rest | 3 | high |
| `charging_low` | weak charging | < 13.0 V at ≥ 600 rpm | ≥ 13.3 V running | 3 | high |
| `voltage_high` | over-charging | > 15.2 V at ≥ 600 rpm | ≤ 14.9 V running | 3 | high |
| `voltage_fluctuation` | unstable charging | range ≥ 1.5 V **and** ≥ 3 reversals in 60 s, only after 30 s of running | range < 0.6 V | — | medium |
| `fuel` | low / critical | ≤ user value (15 / 7 %) | > value + 3 % | 3 | medium / high |
| `fuel_drop` | abnormal drop | ≥ 15 points in 5 min (median of last 3 versus window start) | drop < 5 | — | medium |
| `oil_temp` | high / critical | ≥ 135 / 150 °C | −5 °C | 3 / 2 | high / **critical** |
| `rpm_over` | over-rev | ≥ 6500 rpm | < 6200 | 2 | high |
| `idle_high` | high idle (warm, stopped) | ≥ 1400 rpm | < 1100 | 5 | medium |
| `idle_unstable` | unstable idle | range ≥ 400 rpm in 60 s | < 150 | — | medium |
| `fuel_pressure` | reported zero while running | 0 kPa at ≥ 600 rpm | > 0 | 3 | high |
| `baseline:<key>` | deviation from this vehicle's baseline | \|z\| ≥ 4 vs ≥ 30 samples over ≥ 2 days, same operating condition | \|z\| < 2 | 5 | medium |
| `data_quality:<key>` | implausible readings | out of physical range | back in range | 3 | low |

How the rules behave:
- **Engine state** is considered: resting rules need rpm 0 or absent, charging rules need ≥ 600 rpm.
- **Battery versus ECU voltage:** `battery_v` (measured by the adapter) and `control_voltage_v` (reported by the ECU) are never mixed. Switching source resets the streak, and every voltage alert names its source.
- **No battery verdict from one reading:** every rule needs consecutive samples.
- **Plausibility checks:** values outside the sensor's physical range, or implausible jumps within 15 s (e.g. coolant +25 °C), are treated as missing. They never count toward an alert.
- **Vehicle-specific thresholds:** the user's thresholds come first, then thresholds the backend reports from manufacturer specs (`GET …/alert-thresholds`), then the generic defaults. Bounds and ordering are validated (`AlertThresholds.fromJson`).

**Not monitorable as live values:** oil pressure, transmission temperature and tire pressure have no standard OBD-II Mode 01 PID. They are covered through their DTCs (`P0520–P0524`, `P0218`, chassis codes), and the settings screen says so. Every other rule runs only if the vehicle reported that value.

## 5. Notification management (spec §3)

| Feature | Where |
|---|---|
| Five severity levels | Existing enum (`critical, high, medium, low, info`) |
| In-app notifications plus history | `NotificationCenter` (persisted, 300-item cap) |
| Device notifications | `LocalSystemNotifier` (flutter_local_notifications) |
| Sound | Two original synthesized tones: `assets/sounds/drivescope_critical.wav` (urgent, 1.7 s) and `drivescope_warning.wav` (chime, 0.5 s). Android: raw resources on dedicated channels. iOS: copied to `Library/Sounds` at start-up, so no Xcode project change was needed. |
| Vibration | Android channel patterns (long for critical); in-app haptics (`HapticFeedback`) when the app is in the foreground |
| Read / unread, timestamps, vehicle-specific | Existing plus vehicle filter |
| Deep link to fault/sensor | Notification tap → `notificationOpenRequests` → `openNotificationLink` |
| Preferences and thresholds | `MonitoringSettingsScreen`, plus the existing per-type sheet |
| **Duplicate prevention** | Existing `dedupeKey` ledger plus id dedupe |
| **Cooldown** | Existing per-type cooldowns (new types: fuel/oil 30 min, status change 6 h) |
| **Hysteresis** | Separate enter/exit thresholds and exit confirmation in the evaluator (§4.2) |
| **Abnormal-reading validation** | Physical range and step checks (§4.2) |
| **Escalation** | While a condition (`conditionKey`) is unresolved, repeats at the same or lower severity are suppressed; a higher severity always passes. Configurable **reminders** re-alert unresolved, unacknowledged high/critical alerts every 5/10/15/30 min (default 10, max 3) and can be turned off. |
| **Recovery detection** | Confirmed recovery marks the alert resolved ("cleared at 12:05 — temperature back to 96 °C"), removes its OS notification, and re-arms the condition, so it alerts again if it returns |
| **Critical stays visible** | Unresolved, unacknowledged critical alerts are: ongoing/non-dismissable OS notifications with "View details" and "Acknowledge" actions; a persistent `MaterialBanner` across all screens; and a sticky panel at the top of the notification center |

**Delivery matrix** (defaults; each is user-configurable):

| | Critical | High | Medium | Low / Info |
|---|---|---|---|---|
| In-app list | ✓ | ✓ | ✓ | ✓ |
| Device notification | ✓ sticky, critical sound | ✓ warning sound | ✓ warning sound | — (configurable) |
| In-app toast (foreground) | banner instead | ✓ | ✓ (not while the car is moving) | — |
| Haptic (foreground) | heavy | medium | — | — |
| Reminder | ✓ | ✓ | — | — |

## 6. Background monitoring (spec §4)

| Platform | What is technically possible, and what was done |
|---|---|
| **Android** | `ForegroundServiceMonitorHost` (flutter_foreground_task) starts a `connectedDevice` foreground service with a low-importance ongoing notification ("DriveScope is monitoring your vehicle • last fault scan 12:01") and a **partial wake lock**. The **same** Dart isolate, BLE connection and timers keep running. There is no second isolate and no second Bluetooth connection. The service stops when the user disables it, disconnects on purpose, removes the vehicle, swipes the app away (`stopWithTask`), or after 10 minutes of unexpected disconnection, so the wake lock never lingers. Battery optimisation is respected: the settings screen shows whether the app is restricted and offers to open the system page; the app never requests the exemption itself. |
| **iOS** | iOS suspends apps in the background, and nothing allows a free-running polling loop. **No background claim is made.** The status shows "المراقبة في الخلفية غير متاحة" (background monitoring unavailable), and monitoring resumes immediately when the app returns. `bluetooth-central` was deliberately **not** added, because it would not make polling run and would add App Store review burden. |

**Status display** (`deriveMonitoringStatus`):
- "Active"
- "Paused" (disabled by the user, no registered vehicle, unsupported vehicle, VIN mismatch, or **stalled**: no successful cycle for 150 s)
- "Vehicle disconnected" (`STAT?` reports no ECU or standby)
- "Bluetooth disconnected"
- "Background monitoring unavailable"

The status is derived from facts only (last successful cycle, connection, app lifecycle, whether the service actually runs). It is shown:
- in the home overview card;
- at the top of the notification center;
- in Settings;
- and in the Android ongoing notification.

**Sampling:** sensors are read every 5 s (≈10 s legacy), independently of the 60 s DTC scan, so safety readings never wait for it. A coolant-critical alert is confirmed after 2 samples (≈ 10 s; 4 s on the Live Data screen).

## 7. Notification center UI (spec §5)

`lib/screens/notifications_screen.dart` (same public API, new optional parameters):

- **Every card shows:** title, description, vehicle (when several vehicles are listed), severity, time, sensor value and unit, DTC, affected system, odometer, recommended action, read/unread dot, and resolved/acknowledged state.
- **Filters** (pinned row of menus): vehicle (current / all / each known vehicle), severity (multi-select), category (faults, engine and sensors, electrical, fuel, maintenance, connection, vehicle health), date (24 h / 7 days / 30 days / all), plus a "clear filters" button that is always visible.
- **Header:**
  - the monitoring status strip (tap → monitoring settings);
  - the sticky critical panel with "تم الاطلاع" (acknowledged);
  - a "no results for this filter" empty state.
- **Motion:**
  - existing `MotionEntrance`, `MotionPress` and `AnimatedContainer` read-state transitions;
  - a status dot that pulses 3 times and then stays still (no endless animation);
  - all of it honours reduce-motion and the "vehicle in motion" policy.
- `MonitoringSettingsScreen` (new):
  - automatic scan, sensor monitoring and background toggles;
  - device notifications (with permission state and a "grant" action), sound, vibration, minimum severity, reminders, per-type toggles;
  - per-vehicle thresholds (steppers within safe bounds, with a reset action);
  - live facts: last scan, next scan, scans since connection, last change, last sensor read.

## 8. Vehicle image customization (spec §6)

**Files:**
- `lib/services/vehicle_image_processing.dart`
- `lib/services/vehicle_image_repository.dart`
- `lib/data/vehicle_image_store.dart`
- `lib/models/vehicle_image.dart`
- `lib/screens/vehicle_image_editor.dart`
- `lib/widgets/vehicle_image_card.dart`

| Requirement | Implementation |
|---|---|
| Edit option on the vehicle card | A pencil button on the image in `HomeVehicleCard` opens a sheet with: gallery, camera, restore default, and sync state. |
| Gallery / camera | `image_picker`. The OS asks for permission **only when the user taps**. Android uses the system photo picker and the camera intent; no `CAMERA` permission is declared. iOS usage strings were added. |
| Preview, crop, adjust | `VehicleImageCropScreen`: a 16:9 frame matching the card, pinch-zoom and pan (`InteractiveViewer`), 90° rotation, then a preview of the exact result before saving. The image is first normalized in an isolate (EXIF orientation applied, metadata removed, ≤ 2048 px), so the preview equals the result. |
| Replace / restore | `saveCustom` writes the new file, then the metadata, then deletes the old file. `restoreDefault` deletes the custom image locally and queues `DELETE …/image`. |
| Per vehicle | Keyed by `vehicle:<id>`; the file name is derived internally. |
| Original API image preserved | The Wikimedia image is never stored or modified. The custom image only has display priority, and refreshing API data cannot touch it. |
| Persist across restarts | File in app-private Application Support, plus metadata in SharedPreferences |
| Backend sync | Outbox kind `vehicleImage` (the latest request wins). Upload is multipart with a SHA-256 check; endpoint missing → "saved on this device only"; validation failure → "upload failed" plus the reason. Another device's image is downloaded at most every 6 h and verified against its hash. |
| Caching | In-memory LRU (6 images) → disk file. A single shared `VehicleImageService` caches the default-image lookup app-wide. `Image.memory` is decoded at display width (`cacheWidth`). |
| Size and quality | JPEG q85 (reduced stepwise if needed), ≤ 1280 × 720, ≤ 600 KB |
| Validation | Format checked from magic bytes (JPEG/PNG/WebP; HEIC/GIF rejected with a clear message), ≤ 20 MB input, ≤ 40 MP, ≥ 320 × 180, pre-decode header check against decompression bombs |
| Failures | Permission denied, camera errors, unreadable images and upload failures each show a specific Arabic message; the local image is always kept. |
| Fallback | Custom image → API image → car icon |
| Card layout | Unchanged: logo, make, model, year, VIN and odometer tiles are untouched. A "custom image" badge is added. |

## 9. Backend integration (spec §7)

Twelve endpoints (VM1–VM12) are specified in `VEHICLE_MONITORING_BACKEND_REQUIREMENTS.md`. VM1 reuses the existing scans endpoint; VM2 and VM4 were already in the client but are not yet on the server; the rest are new. All calls go through the outbox, so the app works today without them.

## 10. Security and privacy

- **Vehicle isolation:**
  - every backend path requires `vehicle:<id>`, and bodies whose `vehicleId` differs are refused before sending;
  - DTC results are dropped if the vehicle or VIN changed during the read;
  - snapshots, thresholds, images and notifications are keyed per vehicle.
- **Images:**
  - EXIF/GPS and device metadata are stripped twice (on normalization and on output);
  - stored in app-private storage only;
  - safe internal file names (path traversal is rejected, and metadata with unsafe names is ignored);
  - downloads are HTTPS only, the bearer token goes **only** to the API host, bytes are verified against the SHA-256, and content type and size are checked;
  - a server confirmation with a different hash is rejected.
- **Read-only diagnostics:**
  - monitoring sends only read commands (`03/07/0A/01xx/BATT`);
  - tests assert that no `04`/`DTCCLR` is sent.
- **Notification payloads** contain vehicle data only. They are uploaded only for registered vehicles, through the authenticated client.
- **Permissions are minimised:**
  - `RECEIVE_BOOT_COMPLETED` (merged in from a plugin) is explicitly removed; monitoring never starts on its own after a reboot;
  - no camera or storage permission is declared on Android;
  - the notification permission is requested when monitoring first starts, or when the user enables device notifications.
- **Corrupt local data** is backed up, never silently wiped (same policy as `NotificationCenter`).

## 11. Performance and battery

- **One BLE queue,** with low priority for background work. Firmware v2 batches up to 5 PIDs per request on CAN.
- **Network:**
  - backend calls happen only on change (scans) or are debounced (preferences);
  - image lookups are cached and rate-limited (6 h);
  - alert uploads are bounded by the alert engine's dedupe/cooldown.
- **UI updates:**
  - the controller notifies listeners only when monitor-visible state changes, not on every tick;
  - background text updates happen only when the text changes.
- **Timers:**
  - the reminder timer exists only while something needs reminding;
  - all timers are cancelled on `dispose` (tested: no pending timers);
  - the foreground service and wake lock stop 10 minutes after an unexpected disconnection.

## 12. Files

**New (lib):**

| File | Purpose |
|---|---|
| `lib/controllers/app_controller_monitoring.dart` | Integration hub |
| `lib/services/vehicle_monitor.dart` | Scheduler |
| `lib/services/dtc_change_detector.dart` | Snapshot diff |
| `lib/services/dtc_classifier.dart` | Local DTC classification (plus the shared system mapping) |
| `lib/services/alert_dispatcher.dart` | Delivery and reminders |
| `lib/services/system_notifier.dart` | OS notifications |
| `lib/services/background_monitor_host.dart` | Foreground service |
| `lib/services/monitoring_settings.dart` | Persisted preferences, thresholds, snapshots, vehicle names |
| `lib/services/vehicle_image_processing.dart` | Image validation and processing |
| `lib/services/vehicle_image_repository.dart` | Image storage, priority and sync |
| `lib/data/vehicle_image_store.dart` | Private file store |
| `lib/models/monitoring.dart` | Status and preferences |
| `lib/models/vehicle_image.dart` | Image models |
| `lib/screens/monitoring_settings_screen.dart` | Settings UI |
| `lib/screens/vehicle_image_editor.dart` | Image options and crop UI |

**Modified (lib):**

| File | Change |
|---|---|
| `lib/controllers/app_controller.dart` | Injected services, lifecycle hooks, `_persistDtcScan` returns the session and updates the snapshot, `_onLiveSample` handles recovery and baseline, shared scan payload helper, new outbox kinds |
| `lib/services/local_alert_rules.dart` | New rules, recovery, validation, thresholds, DTC enrichment, status-change alert |
| `lib/services/notification_center.dart` | Conditions, resolve, acknowledge, streams, new cooldowns |
| `lib/models/vehicle_notification.dart` | 3 new types, categories, 11 optional fields |
| `lib/services/health_backend_api.dart` | New endpoints, insertions only |
| `lib/services/diagnostic_scan_service.dart` | Optional `priority` on `readDtcsQuick` |
| `lib/services/health_analysis_engine.dart` | Delegates to the shared system mapping; identical behaviour |
| `lib/data/pending_submission_queue.dart` | 5 new kinds and labels |
| `lib/screens/notifications_screen.dart` | Filters, details, critical panel, status strip |
| `lib/screens/home_widgets/vehicle_overview.dart` | Monitoring stat, live notifications screen, settings route |
| `lib/screens/home_widgets/vehicle_card.dart` | Edit image button |
| `lib/widgets/vehicle_image_card.dart` | Custom priority, edit button, badge, shared cache |
| `lib/screens/settings_screen.dart` | Monitoring entry |
| `lib/main.dart` | Lifecycle listener, in-app alerts, notification taps, critical banner |

**Platform and assets:**

| File | Change |
|---|---|
| `pubspec.yaml` | Dependencies `flutter_local_notifications`, `flutter_foreground_task`, `image_picker`, `path_provider`, `image`, `crypto`; dev dependency `fake_async`; asset `assets/sounds/` |
| `android/app/src/main/AndroidManifest.xml` | Notification, vibrate, foreground-service (`connectedDevice`) and wake-lock permissions; foreground service declaration; boot permission removed |
| `android/app/build.gradle.kts` | Core library desugaring (required by flutter_local_notifications) |
| `android/app/src/main/res/raw/` | Sounds plus `keep.xml` (R8 resource keep) |
| `android/app/src/main/res/drawable/ic_stat_drivescope.xml` | Monochrome notification icon |
| `ios/Runner/Info.plist` | Camera and photo usage descriptions |
| `ios/Runner/AppDelegate.swift` | `UNUserNotificationCenter` delegate, for foreground presentation and taps |

**Tests (new):**
- `test/vehicle_monitor_test.dart` (11)
- `test/smart_alerts_test.dart` (31)
- `test/alert_dispatcher_test.dart` (7)
- `test/vehicle_image_customization_test.dart` (17)
- `test/app_controller_monitoring_test.dart` (8)
- `test/monitoring_ui_test.dart` (5)

**Nothing was deleted.**

## 13. Dependencies added

| Package | Why |
|---|---|
| `flutter_local_notifications` | OS notifications, channels, sounds, actions, taps |
| `flutter_foreground_task` | Android foreground service and wake lock (used on Android only) |
| `image_picker` | Gallery and camera |
| `path_provider` | App-private image directory and iOS `Library/Sounds` |
| `image` | Pure-Dart decode, crop, resize and JPEG encode; EXIF stripping (was already a transitive dependency) |
| `crypto` | SHA-256 for image integrity (was already a transitive dependency) |
| `fake_async` (dev) | Deterministic timer tests |

## 14. Limitations (honest list)

1. **Not run on real hardware or a real backend.** Bluetooth timing, ECU response times, OS notification appearance and sound, foreground-service behaviour under Doze and OEM battery savers, and camera/gallery flows are untested in reality.
2. **Native builds not produced.** The Gradle desugaring line, the manifest service entry and the AppDelegate change follow each plugin's documentation but were not compiled here.
3. **iOS background monitoring is not possible** with this request/response firmware protocol (§6).
4. **Legacy firmware** reads stored codes only (no pending or permanent codes), samples sensors about every 10 s, and has no ECU-link status, so "vehicle disconnected" is shown only as repeated read failures.
5. **Thresholds are generic** until the backend supplies manufacturer values (VM8). The UI and every alert body say so.
6. **Oil pressure, transmission temperature and tire pressure** are not standard OBD-II live values. They are covered only through DTCs.
7. **iOS time-sensitive delivery:** critical alerts use `InterruptionLevel.timeSensitive`, which requires the "Time Sensitive Notifications" capability in the Apple developer account. Without it, iOS delivers them as normal alerts. True "critical alerts" that bypass silent mode need an Apple entitlement and were not requested.
8. **Android channel sounds** cannot change after a channel is created. The app picks between four channels (critical, warning, vibrate-only, silent) according to the sound and vibration settings, and the user can still change each channel in system settings.
9. **The sound files are simple synthesized tones** made for this project. Replace them with branded sounds by overwriting the same file names in both `assets/sounds/` and `res/raw/`.

## 15. Manual test plan (on a real phone and car)

1. Pair the device and connect with the engine running. The home "المراقبة" (monitoring) stat shows "نشطة" (active). About 15 s later the settings screen shows "آخر فحص تلقائي" (last automatic scan), and then every ~60 s.
2. Unplug a sensor to create a code, or use a simulator with `P0217`. A sticky OS notification appears with the critical sound and the banner shows on every screen. Tapping it opens the fault details; "تم الاطلاع" (acknowledged) clears the banner.
3. Clear the code with a separate tool. On the next automatic scan the alert shows "زالت الحالة" (condition cleared) and the OS notification disappears.
4. Watch the coolant rules with an OBD simulator: 106 → 113 → 121 °C. You should get one alert per level, no repeats while stable, and a resolved state after 3 readings below 108 °C.
5. Turn Bluetooth off and on. The status follows; monitoring resumes without user action.
6. Android: lock the screen for 10 minutes with the engine on. The ongoing notification stays and the scans continue (check timestamps afterwards). Disconnect on purpose: the service stops.
7. iOS: background the app. The status reads "غير متاحة في الخلفية" (unavailable in background) on return, and monitoring resumes immediately.
8. Vehicle image:
   - gallery and camera flows (including denying the permission);
   - crop, rotate, preview, save;
   - restart the app and check the image is still there;
   - restore default;
   - with two vehicles, each keeps its own image.
