# Driving Mode 3D redesign and CarImagesAPI — implementation report

Implements `DRIVING_MODE_3D_REDESIGN_CARIMAGES_API.md`. Date: 2026-12-20.

## 1. Executive summary

Driving Mode («وضع القيادة») can now show a model of the user's actual car from CarImagesAPI, through our own server, next to the existing body-type models. The dashboard was redesigned as the «شريط العدادات» (instrument rail), which the owner chose on 2026-12-20. The camera, scenes and motion engine were extended rather than replaced.

Three facts shape everything else:

1. **CarImagesAPI's 3D models are one piece.** The demo file has one mesh and one baked texture, with no separate wheels, doors or lights, and the paint can't be changed. So the wheels cannot turn on them. The owner chose to keep the real-look model by default, with a setting that swaps in the body-type model with turning wheels while driving.
2. **On the free plan the watermark is baked into the model.** The app shows it as it is and says so. A clean model needs a paid plan (from $490 a year). **No plan was bought.**
3. **The 3D endpoint needs both the key and the secret**, so only our backend can call it. The server part is not built yet (`CARIMAGES_API_BACKEND_REQUIREMENTS.md`). Until it exists, Driving Mode keeps using the bundled models and sends no new request.

Nothing was deleted. No firmware, OBD request or live-data service changed.

## 2. Problems in the old Driving Mode

| Problem | Cause |
|---|---|
| The car does not look like the user's car | Bundled models show a body type (sedan, SUV…), not a make or generation |
| No real-car model source | The server library was written but never had a provider (`3D_VIRTUAL_GARAGE_IMPLEMENTATION_REPORT.md` §9) |
| Dashboard showed speed and RPM only | No coolant, battery, fuel, trip distance or time, connection state |
| A row of camera chips covered the car | All driving cameras sat inline in the panel |
| No full screen while driving | The full-screen button was hidden during motion |
| Missing camera angles | No low angle, front, rear, right side or top while driving |
| No minimal scene | Five photo scenes only |
| A third-party GLB would have shown wrongly | Files about 1 unit long were not rescaled (the old check was `< 1`, and these are 1.0005); glTF's default metalness 1 turns a painted car almost black; files without normals render faceted |
| Leaning a one-piece model sinks its tyres | Body lean rotated everything except `wheel_*` nodes, and a fused model has none |

## 3. New design overview

**Instrument rail** (`GarageDriveCluster`): two existing `LiveGauge`s (speed, RPM). Below them, five compact readouts: coolant, battery, fuel, trip distance and trip time. Then a footer with the data state («بيانات حية» / «القراءات متأخرة» / «البيانات الحية غير متاحة»), a camera button and a full-screen button, and one line of notes. It scrolls on short screens and keeps 5 readouts per row (3 below 340 px).

- **Warnings** use the vehicle's own alert thresholds (`activeVehicleThresholds`: coolant warn 105 / critical 120 °C, battery, fuel) and the app's warning and error colours. Readings that never arrive show «—» and «لا تصل». Stale ones are muted, with a clock icon.
- **Cameras** move into a sheet (`showGarageCameraSheet`) with 10 angles and cinematic shots. Changing the angle never reloads the model. The passenger lock is unchanged: cameras are for passengers while moving.
- **Full screen while driving** keeps a small speed and data-state pill (`GarageDriveHud`), so warnings are never hidden.
- **Provider photo** (`GarageProviderPhoto`) under the loading progress, and as the fallback before the user's saved photo. It is always labelled «صورة من المزوّد، ليست مجسّماً».

The visual identity is unchanged: the same `GarageGlass` surfaces, `Palette` colours, type scale and accent. It works in Arabic and English, light and dark mode, and with the user's own colours.

## 4. Technologies

No new dependency. Still Three.js 0.187.0 in the isolated WebView (`assets/virtual_garage/engine.html`), whose page may not open any network connection. Models reach it as bytes from Flutter after checks, exactly as before.

## 5. Architecture

```
GET /garage/models/  (our backend; it alone calls CarImagesAPI with key + secret)
        │  provider candidates (§6 of the backend file)
GarageModelRemote ──► GarageModelLibrary ──► GarageModelMatcher ──► GarageMatch(+catalogIssue)
        │                  │ load: expiry check, HTTPS host, no redirects,
        │                  │       size + SHA-256 + GlbValidator
        │                  └─ GarageModelCache: copy only until provider.cacheUntil
        ▼
GarageController ── shownModel (matched, or body-type substitute while driving)
        │            fit {length, normalize} ──► engine endLoad
        ▼
VirtualGarageScreen ── GarageDriveCluster / GarageDriveHud / GarageProviderPhoto
```

| Brief's suggested name | Implemented as (existing names kept) |
|---|---|
| `CarImagesApiProvider` | Backend only. App side: `GarageModelProvider` (record), `GarageModelRemote` |
| `CarImagesVehicleResolver` | Backend (§6 there) + `GarageModelMatcher` |
| `CarImagesModelRepository`, `VehicleModelCacheManager` | `GarageModelLibrary`, `GarageModelCache` (extended) |
| `CarImagesImageRepository` | `GarageModelProvider.preview/previews` + `GarageProviderPhoto` |
| `DrivingMode3DRenderer`, `DrivingModeVehicleViewer` | `GarageEngine` / `WebGarageEngine` (unchanged interface + `fit`) |
| `VehicleModelCapabilityResolver` | Engine `detectCapabilities` (unchanged) + `GarageModelInfo.rigid` |
| `DrivingModeCameraController` | Engine `GarageCamera` (extended) |
| `DrivingEnvironmentController` | Engine `Environment` + `environments.json` (one scene added) |
| `VehicleMotionSynchronizationController` | `VehicleMotionTracker` + engine `Drive` (extended) |
| `VehiclePaintController` | `GarageProviderPaint` (photos only) + existing `GarageLook` |
| `DrivingModeLiveDataOverlay` | `GarageDriveCluster`, `GarageReadouts`, `GarageLinkState`, `GarageDriveHud` |
| `DrivingModePerformanceManager` | Existing quality tiers and frame-on-demand loop (unchanged) |
| `VehicleModelFallbackController` | `GarageController` phases + `GarageModelLibrary.match/animatedFor` |

## 6. CarImagesAPI integration

**Used:** catalog, model and generation lookup, and the 3D model endpoint (all through the backend); 2D photos in the original paint and in the six colours; signed-URL expiry; caching while subscribed. Details: `CARIMAGES_API_FEATURES_ANALYSIS.md`.

**Not used, and why:**

- **JavaScript loader and `model-viewer`.** They need the key in the page and load scripts from Google. Our page allows no network, and our engine already does more.
- **Undocumented endpoints** (`/api/v1/search/vehicles`, `/api/v1/signed-model-urls`). The brief forbids them.
- **Lighting, backdrop and rotation options.** They exist only in the loader.
- **Paint on the GLB.** The provider doesn't support it.

## 7. Model loading workflow

1. The selected vehicle changes → `GarageController._open` → `library.match(query)` (make, model, year, generation, trim, body, market; no VIN or ids).
2. Our server returns candidates, its own and the provider's. If it fails, the reason is kept (`GarageCatalogIssue`), and provider copies that may still be kept are added for offline use.
3. The matcher picks the best. An approximate or under-review result waits for the user's approval, as before.
4. `library.load`:
   - an expired signed URL fails at once (no request);
   - only HTTPS from allowed hosts, with no redirects;
   - `401` → refused, `403`/`410` → expired, `429` → rate limited;
   - then size, SHA-256 and `GlbValidator`;
   - the copy is kept only while `cacheUntil` allows it.
5. An expired link is renewed once automatically (`_renew`), without resetting the look or the motion.
6. The engine gets `fit: {length, normalize}` for provider files.
7. Two requests for the same file share one download. Switching vehicle or leaving cancels the old one.

## 8. Vehicle matching

The existing `GarageModelMatcher` rules, plus:

- **The provider's generic placeholder** never enters matching.
- **A shape generated from a photo** always adds «شكل أُعيد بناؤه من صورة», so the best possible result is «تطابق الجيل», never «تطابق تام».
- **A different generation or year** gives «شكل تقريبي» and needs approval.
- **Make and model** come from our catalogue keys, not fuzzy search. A mapping table lives on the server (backend file §6).

## 9. Motion synchronization

No change to `VehicleMotionTracker`: the same readings (speed `0D`, RPM `0C`), the same stale rules, the same slow-down on data loss, no new OBD request. Additions:

- **One-piece models** (`Drive.rigid`): no lean, bounce or idle shake, so the tyres stay on the road. The road and scenery still move at the real speed.
- **Speed lens:** the lens opens by up to 4° with the real speed, eased, and only with «effects» on and without reduced motion.
- **«المجسّم أثناء القيادة»** (`GarageDrivingModel`):
  - «مجسّم سيارتي» (default) keeps the provider model.
  - «نوع الهيكل بعجلات تدور» swaps to the bundled body-type model when the car starts moving, and back when it stops. That is one swap per trip, because the road stays 25 s after a stop.

## 10. Cameras

Added `low` (near the road, front corner; the camera height stays above the floor), plus `front`, `rear`, `right side` and `top` as driving cameras, making 10 in all with cinematic shots. Stored names are unchanged, so existing preferences still load. The default driving camera can be chosen in settings, as before.

## 11. Lighting, shadows and scenes

- **Provider models:** smooth normals computed, metalness capped at 0.08, roughness at 0.62, environment reflections at 0.85. They then read as painted bodywork under the scene's image lighting and cast the same contact and sun shadows as the bundled cars. The texture, and any watermark in it, is untouched.
- **New scene «طريق بسيط» (`drive_minimal`):** a graphite road with studio light, fog hiding the road's end, sparse posts and no photo. It is the lightest scene.
- The other five scenes are unchanged. They stay labelled as simulations, not the real route.

## 12. Files

**New**

| File | Contents |
|---|---|
| `lib/widgets/virtual_garage/garage_provider_photo.dart` | `GarageProviderPhoto` |
| `test/carimages_integration_test.dart` | 20 tests |
| `CARIMAGES_API_BACKEND_REQUIREMENTS.md`, `CARIMAGES_API_SETUP_GUIDE.md`, `CARIMAGES_API_FEATURES_ANALYSIS.md`, this report | Documentation |
| `.env.example` | Backend variable names, no values |

**Changed**

| File | Change |
|---|---|
| `lib/models/garage_model.dart` | `GarageModelProvider`, `GarageProviderPaint`, `GarageCatalogIssue`, `GarageDrivingModel`; `GarageModelInfo.provider/lengthMetres/record/rigid`; `GarageDifference.generatedFromPhoto`; `GarageMatch.catalogIssue`; 5 driving cameras |
| `lib/services/garage_model_matcher.dart` | Drops placeholders; adds the generated-from-photo difference |
| `lib/data/garage_model_library.dart` | New failures; several CDN hosts; expiry check; status mapping; licence-bound cache with offline reuse; `animatedFor`; `issueOf` |
| `lib/controllers/garage_controller.dart` | `shownModel`, substitute while driving, automatic link renewal, `fit`, provider photo and colour choice |
| `lib/widgets/virtual_garage/garage_engine.dart` | `loadModel(fit:)` |
| `lib/widgets/virtual_garage/garage_motion_panel.dart` | Instrument rail and its parts, camera sheet, full-screen pill, driving-model setting |
| `lib/widgets/virtual_garage/garage_strings.dart` | Arabic and English text |
| `lib/screens/virtual_garage_screen.dart` | Rail inset, full screen while driving, provider photo, provider notes in match details |
| `tool/virtual_garage/engine/src/camera.js`, `main.js`, `drive.js`, `materials.js` | Low view, speed lens, fit and normalisation, rigid drive |
| `assets/virtual_garage/engine.html` | Rebuilt (`npm run build`), 706 KB script |
| `assets/virtual_garage/environments.json` | `drive_minimal` |
| `tool/virtual_garage/engine/test/drive.test.mjs` | 3 tests |
| `test/virtual_garage_screen_test.dart` | Fake engine records `fit`; camera test uses the sheet; 4 new tests |
| `test/garage_logic_test.dart` | Six driving scenes |
| `UI_COMPONENT_REGISTRY.md` | New section |
| `.gitignore` | `.env`, `.env.*` ignored; `.env.example` kept |

**Formatting side effect, not part of the feature:** a formatter run covered `lib/` by mistake and re-wrapped long lines in 33 other files. With all whitespace removed, each of them is identical to before, so no code changed. Restoring them needs the owner's approval (§17).

## 13. Reused, unchanged

`VehicleMotionTracker`, the live data service and its polling, `LiveGauge`, `AlertThresholds`, `TripLogController.activeTrip`, `GlbValidator`, `HealthBackendApi`, `GarageStore`, `GarageGlass`, `GarageChoice`, `GarageLabel`, the engine's quality tiers, frame-on-demand loop, environments, roads and cinematic director, the passenger lock and the body-signal path.

## 14. Performance

- **Requests:** one catalog request when the vehicle changes, and one more only to renew an expired link. None per frame, reading or camera move.
- **Downloads:** provider files are 1.4–1.8 MB, once per generation, shared between simultaneous requests, and cancelled on switch.
- **Geometry:** about 11 k triangles, lighter than the bundled 30–65 k.
- **Rendering:** unchanged. The engine still draws only while something moves, and is freed when the screen is left.
- **Rail:** reads values the app already holds; repaints only on the existing 1 s motion tick and on reading updates.

**No device measurements were taken this time** (§15), so frame rate, memory and battery for provider models are unmeasured.

## 15. Testing

| Test | Result |
|---|---|
| `flutter analyze lib test tool/virtual_garage` | 3 style hints, all in the 33 re-wrapped files (`curly_braces_in_flow_control_structures`). None in the changed feature files |
| `flutter test -j 2` (whole suite) | **1,465 passed, 0 failed** |
| Engine `npm test` | **10 passed** (7 before + 3 new) |
| New integration tests | 20 passed: provider record, honest matching, placeholder, generations, colours, lengths, settings, catalog 429, expired link without a request, 401/403/410/429/502 mapping, no copy without permission, offline copy then deletion when the permission ends, substitute model |
| New widget tests | 4 passed: coolant warning and «لا تصل», full screen while driving, provider fit and one-piece note, one swap per trip |
| Existing layout tests | Pass at 320 px with text ×1.4, 844×390 landscape and 1180×820, in Arabic and English, light and dark |
| Demo GLB structure | Checked (`CARIMAGES_API_FEATURES_ANALYSIS.md` §2), then deleted |
| **iOS Simulator build** | **Failed before compiling.** Flutter reports that CocoaPods is not installed, while the project still has CocoaPods integration (all plugins are Swift Packages now). Also, `~/.zshenv` line 2 contains pasted Flutter output and breaks every shell. Neither was changed |
| **Android emulator** | None installed (`flutter emulators` finds none); Android builds stay with the owner |

**Needs what this session did not have:**

| Needs | Tests |
|---|---|
| CarImagesAPI key and secret | Every real API call, real coverage, 3D flag names, watermark state, signed links |
| Backend implementation | The whole provider path end to end |
| A working iOS build (CocoaPods fixed) or an Android device | Seeing a provider model rendered, frame rate, memory, the rail on a real screen |
| Physical phone | Heat, battery, frame rate on a mid-range device |
| Freematics ONE+ and a real car | Synchronisation, stale data and reconnection in real use |
| A paid plan (owner's decision) | Clean, watermark-free models |

## 16. Known limitations

- **Provider models cannot turn their wheels**, open doors or light lamps; those controls hide themselves, as they already did for any file without the parts.
- **Paint on provider models cannot change.** Only the 2D photo can show the nearest of six colours, after the user taps «عرض الصورة باللون الأقرب لسيارتك (تقريبي)». The registered colour never changes.
- **The model's length** comes from the server or a typical length for the body type, so a real car may be a few centimetres off.
- **The baked lighting** in provider textures can disagree slightly with a scene's sun direction.
- **The rail's inset is fixed at 262 px.** With very large text the rail can cover a little more of the car; it then scrolls.

## 17. Update 2026-12-20 (later the same day): the catalog is on

The owner reported that the old shapes still showed. Two causes in the app:

1. **The catalog was off by default.** Without `--dart-define=GARAGE_MODEL_API=true` the app never asked the server. Render's logs confirm it: no call to any garage route in 30 days. Your backend now publishes `GET /api/garage/models`, `POST /api/garage/model-requests` and `GET /api/garage/files/:modelId/:file` (registered 2026-12-20 14:48), so the switch now defaults to **on**. `--dart-define=GARAGE_MODEL_API=false` turns it off.
2. **Model files were downloaded without the login token.** `/api/garage/files/…` answers 403 without it. Downloads now go through the same session client as every other API call. It adds the token only for the API host, never for other hosts, and the download does not close the shared client.

The catalog list is also accepted as a plain list in `data`, not only in `data.models`. A debug log line `GarageModelRemote: الفهرس أعاد N، قُبل M (من المزوّد K)` shows what came back, with no links or keys.

The server's real reply was **not** checked: it needs a signed-in account, and I can't enter passwords. If the old shapes still show after rebuilding, that log line says why:

- `N = 0`: the server returned no provider model. Check its CarImagesAPI keys and `CARIMAGES_ENABLED`.
- `M < N`: records were missing required fields (`sizeBytes`, `sha256`, `coverage`, `license`, `source`, or a valid `provider`), or used a host the app doesn't allow.

Tests after the change: `flutter test -j 2` **1,466 passed**, `flutter analyze` no issues.

**Second pass, same day.** Still no change seen by the owner. Two more fixes and two new tools:

- **Relative file links** (`/api/garage/files/…`) used to be dropped; the app now completes them with the API host.
- **`GarageCatalogReport`:** the reason for every rejected record. It goes to the run log, and in debug builds it shows at the bottom of the match sheet.
- **`tool/garage/check_catalog.mjs`:** runs the app's exact checks against the real server with a test user's token. Self-tested against a mock; it caught all 3 planted faults.
- **`CARIMAGES_API_BACKEND_VERIFICATION.md`:** what to send to the backend team.

`flutter test -j 2`: 1,468 passed.

## 19. Update 2026-12-21: the «عرض سياراتي» test window

The owner asked for a separate window in the Tools tab to test the server's models, using only the latest API, with every error explained when the car doesn't appear.

**Where:** Tools → «عرض سياراتي» (tool id `my_cars_viewer`, last in the grid, before «إدارة الأسطول»). Same permission as Driving mode (`garage.use`).

**What it uses:** only `GET /api/garage/models/` and the file it points to, fetched now. It never uses the models built into the app or a copy stored on the phone. A run is one catalog request and one file download, so each check spends CarImagesAPI quota on the backend.

**What it shows:**

- **My cars:** the current vehicle, plus fleet vehicles already loaded. Make, model, year and body type are sent the same way Driving mode sends them.
- **The viewer:** the 3D car, rotatable, in the showroom scene.
- **Six steps, each marked passed, passed with a note, failed or not run:**
  1. setup
  2. catalog request
  3. record checks
  4. matching
  5. file download
  6. 3D display
- **When a step fails**, it shows:
  - the reason's title;
  - what it means;
  - what to do, and who does it (you, the server team, or the model provider);
  - the technical details (HTTP code, server code, field name, record ids).
- **Under record checks:** every record, with its own verdict.
- **«نسخ التقرير»** copies a plain-text report for the server team. It contains no links and no token.

**Reasons it can name (33):**

| Step | Reasons |
|---|---|
| Setup | access off (`GARAGE_MODEL_API=false`), not signed in, no car, make or model missing |
| Catalog | no connection, timeout (Render free plan waking up), 401, 403, route missing (404/405/501), 429, server error (5xx), unexpected code, reply shape not understood (lists the keys it saw), empty catalog |
| Records | every record rejected (reason per record: format, id, version, coverage, sizeBytes, sha256, license, source, url, provider, or file host not allowed) |
| Matching | records for another car (lists what each covers), generic stand-in only, under review, approximate (shown with a note) |
| File | signed link expired (before the request, or 410), 401, 403, 429, other HTTP code or redirect, connection cut, over 24 MB, size differs (bytes received), checksum differs, not a usable GLB (Draco, KTX2, limits) |
| Display | no WebGL, the viewer couldn't read the file (with its message), no answer in 40 s |

**Files:**

| File | Change |
|---|---|
| `lib/screens/my_cars_viewer_screen.dart` | New screen, `MyCarEntry`, `probeReportText` |
| `lib/controllers/garage_catalog_probe.dart` | New: runs the steps; `GarageProbeIssue`, `GarageProbeStep`, `GarageProbeRecord` |
| `lib/widgets/virtual_garage/garage_probe_strings.dart` | New: title, meaning, fix and owner for every reason, Arabic and English |
| `lib/screens/home_widgets/vehicle_overview.dart` | Tool entry added |
| `lib/models/garage_model.dart` | `GarageRecordProblem` enum; `problem()` now reads it (same words) |
| `lib/data/garage_model_library.dart` | `load(fresh: true)` skips the stored copy. The size and checksum failures are now told apart: before, both were "checksum" |
| `lib/services/health_backend_api.dart` | `fetchGarageCatalog` returns the reply as it came; `fetchGarageModels` unchanged in behaviour |
| `lib/widgets/virtual_garage/garage_engine.dart` | `modelError`: the viewer's own failure message |
| `lib/controllers/garage_controller.dart` | `queryOf` and `fitFor` shared with the new window (same results) |
| `lib/screens/home_widgets/home_quick_tools.dart` | English subtitle no longer says "14 tools" |

**Tests:** `test/my_cars_viewer_test.dart` has 39 tests. They cover every reason above, the success path, and that no stored copy is used. On screen they check the success state, the failure explanation, the copied report, no car, and 320 px with text at ×1.4. `test/tools_navigation_accent_test.dart` now expects 15 tools. Full suite: 1,507 passed; `flutter analyze` clean. Not checked on a phone: this Mac has no Android emulator, and the iOS build is still blocked (§18.5).

## 18. Remaining dependencies and decisions

1. **Backend:** the garage routes exist now (§17). Make sure `GET /api/garage/models` returns CarImagesAPI records in the shape of `CARIMAGES_API_BACKEND_REQUIREMENTS.md` §3. The app needs no flag any more; add `GARAGE_CDN_HOST` only if files are not on the API host.
2. **Credentials:** follow `CARIMAGES_API_SETUP_GUIDE.md` §2–§5. They go in the backend only.
3. **Plan:** free (watermarked) or paid. This is your decision; nothing was bought.
4. **Licence:** get the provider's written answer on mobile 3D use before a store release (setup guide §9).
5. **iOS build on this Mac:** fix `~/.zshenv` line 2, then either install CocoaPods or remove the CocoaPods integration as Flutter suggests. Both are your call (`Rules.md` §24).
6. **The 33 re-wrapped files:** approve restoring them to their committed state, or keep the new wrapping.
