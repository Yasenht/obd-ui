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
| Reading that already includes the trip | Trips that **started** before the reference reading contribute 0, even if they ended after it (server rule) |
| Same drive recorded by two phones (two ids) | Overlapping trips count once, using the longest distance (server rule) |
| Deleted trip coming back from the server | Kept as a removed marker |

## 4. Corrections and conflicts

- **Manual reading** (existing dialog): becomes the new reference. Earlier trips are never reapplied; previous readings and history are kept.
- **Any decrease**: needs confirmation and a **mandatory** reason (wrong entry, cluster replacement, or "other" with typed text). It is saved as `manual` with the reason in `note`, also when the value was read from the vehicle; the server only accepts a lower reading in that form. Negative values and values above 2,000,000 km are rejected.
- **Reference rule (same as the server):** confirmed readings in time order; a reading becomes the reference if it is not lower than the current one, or if it is `manual` with a note.
- **Automatic ECU reading below the confirmed value**: not recorded. Shown once as a conflict; the user keeps the current value or enters a new one.
- **Reading from the server**: accepted only if consistent with the confirmed readings before and after it; a newer date alone is not enough. Its original source is kept.
- **Edited trip**: only the difference is applied. **Deleted trip**: the odometer does not change (owner decision, 2026-12-16). The trip leaves the log and stays in the ledger with its distance and a removed marker.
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

## 8. Server synchronization (`ODOMETER_SYNCHRONIZATION_FRONTEND_CHANGES.md`, 2026-12-12)

| Change | Code |
|---|---|
| Trip edit = same `trip_id` resent → `200` | No special handling needed; the outbox replaces the payload by id |
| `409 TRIP_DELETED` | `_sendPending`: trip deleted locally (store, route, ledger), outbox item removed, no error shown |
| `DELETE …/trips/{id}` | `HealthBackendApi.deleteTrip`; user deletion cancels a pending POST and queues kind `tripDelete` (id `trip-delete:<id>`) |
| `GET …/trips?since=` | `_fetchTripChanges`: fixed `since`, paged by `offset` until `totalCount`; deletions removed locally without a new DELETE; edits replace the ledger copy unless a local POST is still pending. Cursor = largest `received_at`, stored in the ledger with the changes (first sync `1970-01-01T00:00:00.000Z`). A server whose items have no `received_at` is treated as not deployed (first page only, no cursor) |
| `GET …/odometer` | `applyServerOdometer`: authoritative when its reference equals the local one; display = server `km` + local trips it does not count (not received yet, or subtracted because they were deleted). `km: null` keeps the local value. Fetched with the existing pull (vehicle selection, foreground, 15 min) and after the outbox sends trips/readings |
| `ODOMETER_DECREASED` | Stored on the history row and shown as information: "هذه القراءة أقل من العداد المسجّل للمركبة." |
| 404 with `NOT_FOUND`/`VEHICLE_NOT_FOUND` | Not "route not deployed": outbox moves the item to the failed list (`notFound`). 404 without a code still defers 24 h |

Not done (optional): `GET …/odometer/history` (NO3). Server trips from other devices still feed the odometer only; they are not added to the Trips list.

## 9. Known limits

- **Trips must be recorded to count.** Automatic recording is **on by default** (owner's decision, 2026-12-11; `autoRecordDefault: true` in `AppController`). Anyone who saved the switch in Trips as off keeps it off, and then only manually started trips count. A trip needs the Freematics device connected and live engine readings.
- The distance is integrated from speed while connected; gaps are not counted, so a partial trip under-reports. The result is always labelled estimated.
- The first launch after this update also adds already-saved trips that ended after the last confirmed reading.
- The app has no miles setting and no user profile, so values are in km and the greeting uses the vehicle name only.
- The server endpoints above are **not deployed yet**; until they are, the 404 fallback keeps everything local as before.
