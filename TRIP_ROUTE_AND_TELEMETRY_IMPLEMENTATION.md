# Trip Route and Telemetry — Implementation

Scope: `TRIP_ROUTE_AND_TELEMETRY_ENHANCEMENTS.md`. Date: 2026-12-11.
Components: `UI_COMPONENT_REGISTRY.md` (㊸–㊿). Tests: `TEST_REPORT.md` Part 14. Server work: `TRIP_ROUTE_AND_TELEMETRY_BACKEND_REQUIREMENTS.md`.

## 1. GNSS findings (Freematics ONE+ Model B)

| Question | Finding | Evidence |
|---|---|---|
| Firmware used | `Freematics-master/firmware_v5/telelogger` (5.2.x) | Source, `firmware_release/` |
| GNSS enabled | Yes: `GNSS_STANDALONE`, internal or external receiver tried at start | `config.h`, `initGPS()` |
| Available over Bluetooth | **Yes, already:** `LAT`, `LNG`, `ALT`, `SAT`, `SPD`, `CRS` | `telelogger.ino`; the strings are in all three built images (5.1.0, 5.2.0, 5.2.1) |
| Format | One plain number per command; latitude/longitude with 6 decimals | `snprintf("%f")` |
| No fix yet | Replies `ERROR` | Command requires a GNSS object |
| GNSS time, HDOP, fix age | **Not** available over Bluetooth | Not in the command list |

**No firmware change was needed and nothing was flashed.**

Consequences handled in the app:
- The firmware keeps returning the last known position after the signal is lost, with no age. A first position is accepted only once it changes.
- Points carry the phone's time.
- Latitude and longitude are separate commands; a pair more than 1.5 s apart is discarded.

**Not proven:** real reception on the physical device. That needs a drive.

## 2. Route recording

- `TripRouteTrackingService.poll` runs inside the existing live-data cycle, at low Bluetooth priority. No new timer, subscription or OBD request. At most one position (three short commands) every 5 s.
- Only during a trip, automatically with every trip. Owner decision (2026-12-16): the switch and the consent question were removed, and a saved «off» from an older version is ignored.
- Rejected: invalid coordinates, stale or out-of-order points, movement under 8 m, and jumps above 250 km/h (unless three readings in a row agree).
- **Storage:** one append-only file per trip in the app's private folder, saved every 10 points or 30 s. Memory stays small on long trips. A cut-off last line is ignored.
- **Gaps:** over 30 s **and** over 150 m between points. No line is drawn across a gap.
- Rules are in one place: `TripRoutePolicy`.

### Privacy
- Recorded coordinates never leave the phone (with streets on, the map provider learns only the area viewed): not to the server (it has no login yet), not to the AI assistant, not in logs (Bluetooth replies with coordinates are masked). The trip record only holds the point and gap counts.
- Deleting a trip deletes its route; all routes of a vehicle can be deleted at once.

### Map
`TripRouteMap` draws the true route shape to scale (Mercator, scale bar, zoom, pan, fit). No map library was added.

**Street map** (owner's decision, 2026-12-11): OpenStreetMap tiles behind the route, free and without an account.
- Off until the user agrees, with a separate question: loading tiles tells the provider which area is being viewed. The route itself is not sent. The map button shows and hides streets.
- Follows OpenStreetMap's tile rules: only tiles on screen, at most 4 at a time, cached for as long as the service says (7 days if it does not), re-checked with ETag, a 10-minute stop when refused, and the credit always visible. No preloading or offline download.
- "Delete all routes" also clears the saved map images.
- Both can be changed without editing code: `--dart-define=MAP_TILE_URL=…` (empty turns it off) and `--dart-define=MAP_USER_AGENT=…`.
- The free service has no guarantee and may refuse heavy use; choose a paid provider before a large release.

### Phone GPS
Evaluated, not added: it needs a new dependency and location permissions, and the device already provides location.

## 3. Odometer at start and end

- Start: the vehicle's latest reading and its source, fixed for the trip. An ECU reading at the start is preferred.
- End: ECU reading if available, otherwise **start + distance**, labelled estimated. With no known start, both stay empty.
- The vehicle odometer is still updated only by the existing `OdometerSynchronizationService`, once per trip.

## 4. Fuel

| Value | Source |
|---|---|
| Tank level before / after | PID 2F, median of the first / last five readings |
| Fuel used | **Calculated** from fuel rate (PID 5E); otherwise **estimated** from air flow (MAF); otherwise unavailable |
| L/100 km | Only for trips of 1 km or more where fuel and distance cover the same part |

- The MAF estimate assumes petrol and is refused for diesel, electric and gas vehicles.
- A level rise of 8 points is reported as refuelling.
- Percentages are **not** converted to liters: the app does not know the tank size. Fuel volumes are therefore not recorded.

## 5. Automatic start and finish

Every trip is recorded automatically (owner decision, 2026-12-16; the switch was removed). It starts on the first engine-running reading after the device connects. A new connection also clears the pause left by a manual stop.

**Losing the device ends the trip at once** (owner decision, 2026-12-16), on purpose or not. If it reconnects with the engine running, a new trip starts, so a short Bluetooth dropout splits one drive into two trips.

When the device stays connected but the car stops answering, `TripDisconnectHandler` waits 2 minutes of silence (`silenceGrace`). Shorter silences stay inside the same trip as a gap.

| End | Reason | Saved as |
|---|---|---|
| Engine off 60 s | `engineOff` | complete |
| User stops | `userStopped` | complete |
| User disconnects the device | `deviceDisconnected` (immediate) | complete |
| Bluetooth lost or unplugged | `connectionLost` (immediate) | complete |
| Car stops answering while moving | `ecuConnectionLost` | complete |
| Car stops answering while stopped (key off) | `ecuConnectionLost` | complete |
| App closed | `appClosed` (recovered at next launch) | complete |

- Owner decision (2026-12-16): every ended trip is complete. Only trips under 30 s or with fewer than 3 readings stay «بيانات غير كافية». Trips saved earlier as partial are read as complete. Gaps and dropouts stay in `completenessReasons`, and the odometer still treats those distances as possibly short.
- The trip ends at the last real reading; nothing after it is assumed.
- **Existing problem fixed:** the OBD port stays powered with the key off, so battery-only readings kept trips open. They no longer count.
- A scan or manual command does not count as silence.
- Order: save the trip, attach the route, update the odometer, queue the upload. A crash between steps loses nothing.

## 6. Page information

`PageInformationButton` in the app bar (left in Arabic) opens `PageInformationSheet`.

| Page | What moved |
|---|---|
| Trips | «حدود تسجيل الرحلات» card |
| Baseline | «ملاحظات مهمة» card |
| Maintenance Center | «كيف يُحسب الاستحقاق؟» and the intervals note |
| Vehicle Health | «حدود التقييم», methodology, storage note |
| Notifications | Source of alerts |
| Monitoring settings | Values not monitored directly |
| Live Data | Available values |
| Reports, Sync, Vehicle systems | Their explanatory notes |
| Trip route (new page) | How to read the route |

**Kept visible on purpose:** fault-code disclaimer, AI safety notes and disclosure, history privacy warning, connection and Bluetooth problems, scan problems, paused readings.

## 7. Known limits

- Not tested with a real device, car or Android phone.
- Distance still comes from speed, so a trip with missing readings under-reports.
- No miles setting exists in the app.
