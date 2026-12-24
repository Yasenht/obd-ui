# DriveScope performance report — 2026-12-24

Brief: `FULL_APPLICATION_PERFORMANCE_AUDIT_AND_OPTIMIZATION.md`. App code only.

## 1. Summary

The app no longer freezes while it saves sensor readings during a drive. In the same simulated 65-second drive, the longest freeze fell from 509 ms to 30 ms and the total frozen time from 1,281 ms to 190 ms. The first screen appears in 49 ms instead of 165 ms. Opening screens, CPU use and memory did not change clearly.

**Main root cause.** Since account data was encrypted (2026-12-22), every saved text went through AES-GCM written in Dart, on the thread that draws the screens. The largest text, up to 4,000 sensor readings (about 1.2 MB), was decrypted, decoded, sorted, encoded, encrypted and written again in full for each batch of about 16 new readings. While driving that froze the app several times a minute.

## 2. How it was measured

- Tool: `tool/perf/bench_main.dart` (new, development only, not part of the app). It runs the real controller, storage, encryption and screens, with a simulated 26-sensor CAN car, no network, and 4,000 readings, 40 scans, 100 history records and 60 trips already saved.
- Build: macOS **profile** (compiled ahead of time, like a release build), Apple M3. "Before" is a copy of the original code; both versions use the same benchmark file.
- Runs alternate before/after. A pair counts only if the app window stayed visible in both runs. Values are medians, with the range in brackets.
- "Freeze" means the UI thread was busy for longer than one 60 Hz frame (16 ms).
- **No phone was available.** An ordinary Android phone is slower than an M3, so its freezes are longer, but the size of the gain there is not measured.

## 3. Before and after

| Measurement | Before | After | Change |
|---|---|---|---|
| Longest freeze, 65 s drive | 509 ms (349–518) | 30 ms (27–50) | −94% |
| Total frozen time, 65 s drive | 1,281 ms (1,099–1,319) | 190 ms (162–192) | −85% |
| Freeze when 16 readings are saved (short run) | 117 ms (116–118) | 3 ms (3–3) | −97% |
| Freeze when the small block is merged into the archive | 189 ms (118–791) | 16 ms (8–74) | −92% |
| Data written, 65 s drive | 5,509 KB | 38 KB | see note 1 |
| Time to first screen | 165 ms (159–241) | 49 ms (44–71) | −70% |
| Longest freeze at start | 145 ms (136–227) | 41 ms (37–43) | −72% |
| Time until saved data is ready | 165 ms (159–241) | 154 ms (152–156) | no clear change |
| CPU time, 65 s drive | 9.4 s (8.2–10.9) | 8.9 s (8.7–9.8) | no clear change |
| CPU time at start | 0.78 s (0.73–1.08) | 0.85 s (0.78–1.07) | no clear change |
| Peak memory | 265 MB (263–274) | 251 MB (246–255) | −5% |
| Memory at the end | 198 MB (183–243) | 235 MB (217–236) | no clear change; median higher |
| Chat redraw while a reply arrives, 5 messages (debug build, 2 runs) | 4.3 ms | 2.8 ms | −34% |

Navigation: longest block when opening a screen.

| Screen | Before | After |
|---|---|---|
| Health | 20 ms | 16 ms |
| Diagnostic history | 22 ms | 17 ms |
| Trips | 17 ms | 18 ms |
| Reports | 16 ms | 18 ms |
| Faults | 8 ms | 9 ms |

These were already about one frame, and the differences are within the variation between runs.

Notes:

1. The 65-second drive ends before the first merge. A merge writes 1,291 KB once per 240 readings, about every 6 minutes for this car. Including it, the calculated average is about 275 KB per 65 seconds, about 95% less than before.
2. The work moved off the UI thread; it did not disappear. That is why CPU time hardly changes.
3. The drive, start and navigation rows come from three accepted pairs. Two more pairs were rejected because the window was hidden. The two "Freeze when" save rows come from three shorter pairs.
4. Two earlier rounds of runs showed the same direction. They are not in the table: one had a shorter drive, the other had hidden windows.
5. Fixes 6–8, 11, 13, 15 and 16 have no separate before/after timing. They remove work that is visible in the code.

## 4. Issues, causes and fixes

| # | Issue | Root cause | Fix | Files |
|---|---|---|---|---|
| 1 | Freezes while driving | All 4,000 readings rewritten for each small batch | New readings go to a small block (up to 240). The large archive is rewritten only when the block is full, on a background isolate | `lib/data/local_health_repository.dart` |
| 2 | Any large save or load freezes the screen | Encryption ran on the UI thread | Texts of 16 KB or more are encrypted and decrypted on a background isolate. Reads during a save see the new value, and an older save never replaces a newer one or a deletion | `lib/data/data_cipher.dart`, `lib/data/account_storage.dart` |
| 3 | Large stores decrypted on the UI thread | Direct synchronous reads | History, trips, baseline, notifications, outbox, recordings and saved analyses use the background read | `history_repository.dart`, `trip_store.dart`, `baseline_store.dart`, `notification_center.dart`, `pending_submission_queue.dart`, `app_controller.dart` |
| 4 | Extra work at every start | Health data was loaded before the last car was restored: a temporary record was created, then migrated and deleted | It loads once, after the car is restored | `account_host.dart`, `app_controller.dart` |
| 5 | Saves happened more often than intended | The 16-reading limit was reached before the 60-second timer | Limit raised to 64, so the 60-second timer decides. Readings are now also saved when the app goes to the background | `app_controller.dart`, `app_controller_monitoring.dart` |
| 6 | Every saved route file read at every start | A one-time encryption check was repeated | A flag per account records that the check passed; it is cleared when phone data moves into the account | `trip_route_storage.dart`, `account_storage.dart` |
| 7 | Opening a long route froze the screen | Each line decrypted on the UI thread | Large route files are decrypted on a background isolate | `trip_route_storage.dart` |
| 8 | Outbox rewritten after every item sent | One full write per item | Waiting writes are merged; during a long send, at most about one per second plus a final one | `pending_submission_queue.dart` |
| 9 | 4,000 readings copied and searched again on each rebuild | Lists copied by the getter; up to six searches in the health screen | Cached list and per-sensor groups, renewed only when readings change | `app_controller.dart`, `health_screen.dart`, `live_data_screen.dart` |
| 10 | Live charts repainted every second without new data | A new list for each build; no separate layer | Same list until a new reading arrives, and a separate layer for each chart | `live_value.dart`, `health_chart.dart`, `live_data_screen.dart` |
| 11 | Live screen rebuilt every second while covered | The timer ignored visibility | It pauses while covered and refreshes on return | `live_data_screen.dart` |
| 12 | Every assistant message rebuilt for each arriving piece of a reply | Markdown parsed again on each build | Unchanged messages reuse their built content | `assistant_markdown.dart` |
| 13 | Entrance and tab animations repainted their content on each frame | No separate layer | Content is painted once and its layer is moved | `app_motion.dart`, `main_shell.dart` |
| 14 | Repeated sorting in the health analysis; a date formatter per record in search | Work repeated inside loops | Sorted once; one formatter per search | `health_analysis_engine.dart`, `history_screen.dart` |
| 15 | Errors on a sleeping server | A 30 s limit with no retry, while the server was measured at 36.7 s to wake | 60 s in the two clients that do not retry | `vehicle_management_api.dart`, `remote_health_repository.dart` |
| 16 | Independent requests sent one after another | Sequential waits | Score + history, and plan + trips, are requested together | `app_controller.dart` |

**Two faults fixed on the way.** A refresh requested during a running load was ignored, so a scan just saved could stay hidden. Changing cars during a score request could leave the new car without its score.

## 5. Compatibility

- Existing data needs no conversion: the old readings key stays as the archive.
- If someone installs an older version afterwards, that version does not see the newest readings (up to 239 per car).
- If the app is killed, readings from up to the last 60 seconds can be lost. The 60-second limit is not new, but cars with many sensors used to reach the count limit sooner.
- No design, text, feature, dependency or server change. `BACKEND_INTEGRATION.md`: no update needed.
- Security: data is still encrypted with the same key and format. Plain text is never written, and a deleted or erased value is not written back by a late save (tested).

## 6. Tests

| Check | Result |
|---|---|
| Full test suite, original code | 1,871 passed |
| Full test suite, final code | 1,889 passed, 0 failed (18 new) |
| `dart analyze`, whole project | No issues |
| iOS release build, unsigned | Succeeded (48.3 MB) |
| macOS profile build | Succeeded (used for the measurements) |
| Android release build | **Not run**: left to your terminal, as agreed earlier |
| Real phone, car, live server | **Not tested** |

The existing suite covers sign-in, sync, navigation and the screens. New tests: `test/large_storage_test.dart` (order of saves, deletion during a save, damaged data, merging, interruption, vehicle deletion), `test/health_loading_test.dart` (one load at start, refresh during a load), `test/rebuild_cost_test.dart` (no needless rebuild or repaint), and one outbox test. Leaks were checked by reading the code, not with a memory profiler: timers and subscriptions of the main controllers are cancelled on close. Slow networks were not simulated beyond the existing timeout and offline tests.

To repeat the measurement:

```bash
flutter build macos --profile -t tool/perf/bench_main.dart
```

The macOS project needed small build settings on this machine (CocoaPods, minimum version, sandbox). I changed them only in a temporary copy, so this command may not work in the project as it is.

## 7. Remaining, and why

| Item | Why it is still open |
|---|---|
| Phone measurement (start, memory, battery) | No device here. Battery was not measured at all |
| Android writes its whole preferences file for each save | This is how the storage plugin is expected to work; I did not verify it in the plugin source. It is outside the UI thread. Moving readings to files needs your decision |
| The server sleeps (36.7 s first reply) | Hosting plan, outside the app |
| PDF reports are built on the UI thread | Only when the user asks for one; not measured |
| Saving a long live recording still encodes on the UI thread | Only when a recording stops; not measured |
| The maintenance plan is uploaded once per start even if unchanged | Skipping it changes sync behaviour: your decision |
| The driving-mode tab refreshes while hidden, and the trip map redraws with app updates | Found by reading the code; cost not measured |
| APK size (96.7 MB in the earlier audit) | Not part of this work |
