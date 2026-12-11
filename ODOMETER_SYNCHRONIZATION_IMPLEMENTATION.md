# Odometer Synchronization and Smart Welcome Back — Implementation

Scope: `SMART_WELCOME_AND_ODOMETER_SYNCHRONIZATION.md`. Date: 2026-12-11.
Components: `UI_COMPONENT_REGISTRY.md` (㉟–㊷). Tests: `TEST_REPORT.md` Part 13. Server work: `ODOMETER_SYNCHRONIZATION_BACKEND_REQUIREMENTS.md`.

## 1. The idea in one line

> Odometer = last confirmed reading + distance of the trips that reading does not cover.

The value is **computed** from its inputs every time, never incremented. Processing the same trip twice, late, out of order or after a crash gives the same number.

The value shown everywhere is still `MaintenanceCenterController.currentOdometer` (single source of truth). The new service only writes one computed reading into that history.

## 2. Flow after a trip

1. `TripLogController` finishes and saves the trip (unchanged), then calls `onTripCompleted`.
2. `TripOdometerUpdateHandler` validates it: finished, registered vehicle, not "insufficient", distance > 0, average ≤ 250 km/h, ≤ 3,000 km, not in the future. The distance is `TripSummary.distanceKm`, unrounded.
3. `OdometerSynchronizationService` puts the trip in the vehicle's `OdometerLedger` by trip id.
4. `OdometerConflictResolver` computes each trip's contribution.
5. The ledger (trips + audit history) is saved in **one** `SharedPreferences` write.
6. `MaintenanceOdometerSyncHandler` writes the computed reading into the odometer history. This triggers the existing maintenance recalculation and notifications.
7. The reading goes to the existing outbox (`PendingSubmissionQueue`, kind `odometer`).

Trips of a vehicle that is not selected go to that vehicle's own history.

## 3. Why a trip cannot be counted twice

| Risk | Protection |
|---|---|
| Repeated completion event, reprocessing, API retry | Ledger keyed by trip id; the value is computed, not added |
| Crash after the ledger was saved | The reading is written again from the ledger at next launch |
| Crash before the ledger was saved | The trip is still in `TripStore`; `catchUp` processes it at next load |
| Failed ledger save | In-memory copy is dropped; nothing partial remains |
| Corrupt ledger | Raw copy backed up, ledger rebuilt from trips + reference |
| Reading that already includes the trip | Trips ending before a confirmed reading contribute 0. An ECU reading taken up to 2 min before the trip ends covers it all |
| Manual reading during a trip | The distance driven so far is remembered and subtracted |
| Same drive recorded by two phones (two ids) | Overlapping time is counted once |
| Deleted trip coming back from the server | Kept as a removed marker |

## 4. Corrections and conflicts

- **Manual reading** (existing dialog): becomes the new reference. Earlier trips are never reapplied; previous readings and history are kept.
- **Decrease of more than 10 km**: needs confirmation and a reason (wrong entry, cluster replacement, other), stored in the history. Negative values and values above 2,000,000 km are rejected.
- **Automatic ECU reading below the confirmed value**: not recorded. Shown once as a conflict; the user keeps the current value or enters a new one.
- **Reading from the server**: accepted only if consistent with the confirmed readings before and after it; a newer date alone is not enough. Its original source is kept.
- **Edited trip**: only the difference is applied. **Deleted trip**: its distance is subtracted if it still counts (the delete dialog says so).
- **No reading yet**: the app never starts from zero. Distances are kept and an initial reading is requested.

## 5. Data kept

Per vehicle, key `odometer_sync.v1.ledger.<vehicleId>`:
- trips: id, km, start, end, partial, from server, removed, counted km;
- reference reading, current value, last manual correction time;
- unresolved conflict and dismissed conflicts;
- up to 200 audit records: previous, new, cause, source, trip id, time, reason, outbox id.

| Brief identifier | Code |
|---|---|
| `MANUAL` / `ECU_DIRECT` / `TRIP_ACCUMULATED` | existing `OdometerSource.manual / ecu / estimated` (`provenanceId`) |
| `BACKEND_SYNC` | audit cause `backendSync`; the reading keeps its original source |

Reliability (`OdometerReliability`): confirmed, estimated, or low (over 1,500 km of trips, mostly partial trips, or a reference older than 90 days).

## 6. Offline

Trips, ledger and outbox are all stored on the device. The outbox sends on reconnect with the existing idempotency keys. Unsent computed readings of a vehicle share one outbox id, so the newest replaces the older ones and they cannot push trips out of the 300-item queue. Live ECU readings are queued only every 1 km or 10 min for the same reason.

## 7. Welcome Back

- `UserLastActiveTracker`: activity = opening, touching or leaving the app. Background monitoring never counts. The time is stored, and reset when a return is detected, so one absence shows one card even across restarts.
- Threshold: `WelcomeBackPolicy.inactivityThreshold` (48 h), the only place to change it.
- `WelcomeBackMessageService`: templates only, chosen from real data in this order: no vehicle, overdue maintenance, upcoming maintenance, no odometer, automatic odometer, 7+ days, missing specs, general. Wording rotates.
- It does not ask for an odometer update when an ECU reading or recent trips already keep it current.
- The card steps aside for an active critical alert, while driving and during a scan, and waits at launch until the vehicle's data is loaded.

## 8. Known limits

- **Trips must be recorded to count.** Automatic recording is **on by default** (owner's decision, 2026-12-11; `autoRecordDefault: true` in `AppController`). Anyone who saved the switch in Trips as off keeps it off, and then only manually started trips count. A trip needs the Freematics device connected and live engine readings.
- The distance is integrated from speed while connected; gaps are not counted, so a partial trip under-reports. The result is always labelled estimated.
- The first launch after this update also adds already-saved trips that ended after the last confirmed reading.
- The app has no miles setting and no user profile, so values are in km and the greeting uses the vehicle name only.
- Full multi-device consistency needs the server (see the requirements file).
