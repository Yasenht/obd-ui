# 3D Virtual Garage — implementation report

Implements `3D_VIRTUAL_GARAGE_IMPLEMENTATION.md`. Date: 2026-12-16.

## 1. Summary

The active vehicle opens in an interactive 3D garage from the vehicle card on Home. The user can rotate, zoom, sit inside, open doors, hood and trunk, use the lights, change paint, wheels, glass and interior, choose one of nine scenes, and see the state of seven vehicle systems on the car.

Two limits matter most:

- **No model of a real make exists in the app.** The 14 bundled models show body types (sedan, SUV, pickup…). The app says so before the first display and asks the user to accept. Nobody we checked offers manufacturer-approved models by API (§9).
- **The server has no garage endpoints.** The app side is written and tested against a simulated server, and is switched off. See `3D_VIRTUAL_GARAGE_BACKEND_REQUIREMENTS.md`.

No paid service was used and no firmware was changed. The only file deleted is the earlier simple 3D page, `Vehicle3DScreen`, which the garage replaced; the owner approved it on 2026-12-16.

## 2. Rendering technology

**Selected: Three.js 0.187.0 (MIT) in an isolated WebView**, with the app's own renderer as the fallback.

| Option | Result | Why |
|---|---|---|
| **Three.js in `webview_flutter`** | **Selected** | glTF 2.0, PBR, clearcoat, image-based lighting, shadows, animation on the GPU. First-party Flutter plugin. A renderer crash does not stop the app, its monitoring or trip recording |
| flutter_scene 0.24.6 | Rejected for now | Needs Flutter 3.47; the project uses 3.44.8. Versions 0.20.0, 0.18.1 and 0.17.0 were built here and **do not compile** on 3.44.8 |
| Filament (`thermion_flutter` 0.8.0) | Rejected | Android arm64 only. Downloads prebuilt native libraries from a third-party server during every build. Runs inside the app's process, so a native crash would stop monitoring. Judged from its package files; not built |
| `interactive_3d` 2.6.1 | Rejected | Different engines on iOS and Android, so materials and features differ. Not built |
| model-viewer packages | Rejected | Same WebView approach with less control over parts, scenes and security |
| React Three Fiber | Not applicable | For React apps |
| Babylon.js | Not chosen | Comparable to Three.js, with a larger bundle. Not measured |
| Unity | Not justified | Large size and a second runtime for one screen |
| App's own renderer (`Vehicle3DPainter`) | Kept as fallback | Works everywhere, but no textures, reflections or parts |

The screen only knows the abstract `GarageEngine`. Moving to flutter_scene after a Flutter upgrade means writing one class.

### Limits of the selected engine

- Draco and KTX2 files are refused with a clear message. Meshopt is supported.
- No automatic level of detail; quality adapts through resolution, shadows and reflections.
- Scenes are lit from their own generated light panels, not HDRI photos. The mechanism (image-based lighting) is the same.

## 3. Architecture

```
VirtualGarageScreen ── GarageController ── GarageModelLibrary ── bundled assets
   panels, states          state            │                 └─ GarageModelRemote (off)
        │                    │              ├─ GarageModelMatcher
   GarageHealthMap      GarageStore         ├─ GlbValidator
   (AppController)      (this phone)        └─ GarageModelCache
        │
   GarageEngine ── WebGarageEngine ── engine.html (Three.js)
```

| Responsibility | Class | File |
|---|---|---|
| Screen | `VirtualGarageScreen` | `lib/screens/virtual_garage_screen.dart` |
| State | `GarageController`, `GaragePhase`, `GarageEnvironment` | `lib/controllers/garage_controller.dart` |
| Data types | `GarageModelInfo`, `GarageMatch`, `GarageLook`, `GarageVehicleSettings`, `GarageCapabilities` | `lib/models/garage_model.dart` |
| Matching | `GarageModelMatcher` | `lib/services/garage_model_matcher.dart` |
| Library, download, cache | `GarageModelLibrary`, `GarageModelRemote`, `GarageModelCache` | `lib/data/garage_model_library.dart` |
| File checks | `GlbValidator` | `lib/services/glb_validator.dart` |
| Saved settings | `GarageStore` | `lib/data/garage_store.dart` |
| Health map | `GarageHealthMap`, `garageSystemForDtc` | `lib/services/garage_health_map.dart` |
| Engine bridge | `GarageEngine`, `WebGarageEngine` | `lib/widgets/virtual_garage/garage_engine.dart` |
| Panels | see `UI_COMPONENT_REGISTRY.md` | `lib/widgets/virtual_garage/` |
| Engine source | `main.js`, `camera.js`, `materials.js`, `environment.js`, `capabilities.js`, `hotspots.js` | `tool/virtual_garage/engine/src/` |
| Model generator | `build_models.dart`, `glb_writer.dart` | `tool/virtual_garage/` |

## 4. Features

**Complete**

- 360° rotation, limited tilt, pinch zoom, pan, inertia, auto-rotate, free orbit, full screen, reset, eight views including the driver's seat.
- Paint (12 colours, picker, colour code; gloss, metallic, pearl, satin, matte), three rim designs, rim colour, finish and size, window tint, seats and cabin.
- Undo, compare, restore, save; independent for each vehicle. Saving a look never changes the vehicle's details.
- Doors, hood, trunk or tailgate, headlights, taillights, signals, hazard, wheel spin, steering. Only what the loaded file contains is shown.
- Nine scenes defined in `environments.json`; each changes light, reflections, shadows and floor.
- Matching: exact, generation, approximate, under review, unavailable, with listed differences.
- Health map from existing scans, fault records and maintenance; links to fault details, Maintenance Center and «اسأل AI».
- Live strip from readings the app already has.
- Controls stop while the car is moving (5 km/h or more).
- The car drives with the real one: `REALTIME_3D_VEHICLE_MOTION_IMPLEMENTATION_REPORT.md`.
- **Update 2026-12-17:** the garage is now the «وضع القيادة» tab. Most models are licensed modern cars, and eleven places and roads are real photos. How to rebuild them: `tool/virtual_garage/README.md`. Where this report describes the older models or places, that file is the current one.
- Arabic and English, light and dark, the user's colours, reduced motion.

**Partial**

| Item | State |
|---|---|
| Downloading models | Written and tested with a simulated server; no real server |
| Requesting a missing model | Same; the button is hidden until the server supports it |
| Exact interior | Generic cabin, not the real one |
| Factory colours | No reliable source. The user can enter the car's real colours |

**Not done**

- Sunroof: no bundled model has one, so the control never appears.
- AI-generated models: need the server and paid credits (§9).
- Administration panel: none exists in this project; documented for the server.

## 5. Data rules

| Data | Where | Sent to the server |
|---|---|---|
| Vehicle details | Existing vehicle system | As before |
| Real exterior colour | `vehicle_paint_v1` | No |
| Real cabin colour, rim size | `virtual_garage_v1` | No |
| Virtual look, scene, accepted models | `virtual_garage_v1` | No |
| Downloaded models | App's private folder, 120 MB limit | — |

The health map only reads existing data. A system that was not scanned shows «لم يُفحص», never healthy. Brakes, transmission and charging are judged only if a comprehensive scan reported them. Scans older than 14 days are shown as old.

## 6. Security

- The page is bundled. Its content policy allows no network connection and runs one script identified by its hash.
- Every navigation is refused; camera and microphone requests are denied.
- The page can only send known message types. It has no path to OBD, files or the server.
- Downloads: HTTPS, our server or its declared CDN only, no redirects, size limit, SHA-256, then structure checks (external links, size, geometry, texture and node limits) before display.
- Matching requests carry no VIN, vehicle id or user data.
- No keys are stored in the app.

## 7. Tests

- `test/garage_logic_test.dart`: 27. `test/virtual_garage_screen_test.dart`: 34.
- Whole suite: **1235 passed**. `flutter analyze lib test tool/virtual_garage`: no issues.
- iOS simulator (iPhone 17 Pro, iOS 27.2): opened the garage, accepted the model, ran doors, lights, views, scenes, paint, quality and health; six open/close cycles; background and return; the renderer was killed on purpose and the app restored it with the same look. No errors in the log.

Faults found and fixed by testing: a new vehicle kept the previous one's colour; a dead renderer was not noticed; a failed cache stopped the display.

## 8. Performance

iOS simulator on a Mac, debug build. **These numbers do not show how a phone performs.**

| Measure | Result |
|---|---|
| Open to ready | 1.1 s first time, 0.7 s after |
| Frame rate while rotating, highest quality | 59 |
| Drawn per frame | 65,000 triangles in 163 calls; 32,000 in 83 without the floor reflection |
| CPU while rotating | app 7 %, page 15 %, GPU process 13 % |
| CPU when still | about 1 %; the page draws nothing |
| Page memory | about 190–245 MB, freed on leaving |
| App memory after six cycles | 325 → 336 MB |
| Added app size | 7.7 MB, about 2.5 MB compressed |

## 9. Models and licences

- **Bundled models:** made by `tool/virtual_garage/build_models.dart` from the app's own body shapes. Original work; no third-party files, no brands.
- **Three.js:** MIT. Licence text in `assets/virtual_garage/THREE_LICENSE.txt`.
- **Scenes:** generated; no photos or HDRI files.

Provider research (2026-12-16; prices from their pages that day):

| Provider | GLB by API | Use in the app | Cost |
|---|---|---|---|
| [Car Image](https://carimage.dev/docs/3d) | Yes, by make, model and year (beta) | While the plan is active; copies deleted within 30 days after. Not manufacturer-approved. 45–60 MB files | from $59/month + $5 per vehicle and colour |
| [Sketchfab](https://sketchfab.com/developers/download-api/guidelines) | Yes, each user signs in | Per model licence, with credit | not found |
| [CGTrader](https://www.cgtrader.com/pages/terms-and-conditions) | By application | File must be protected from users | per model |
| [TurboSquid](https://blog.turbosquid.com/turbosquid-3d-model-license/) | Not found | No extractable files; Ford models need Ford's approval | per model |
| [IMAGIN.studio](https://docs.imagin.studio/), [JFNet](https://www.jfnet.de/en/3d-car-images), [EVOX](https://evoximages.com/faq/) | Images; no 3D files found | By contract | on request |
| [Meshy](https://www.meshy.ai/pricing) | Yes, from photos | Paid users own the result | from $20/month; about $0.60 per model |
| [Tripo](https://developers.tripo3d.ai/en/pricing) | Yes, from photos | Paid users; the customer carries IP claims | $0.20–$1.10 per model |

None of these grants rights to a manufacturer's design or badge. Legal advice is needed before showing a real make.

## 10. Adding models and scenes

- **Change a bundled shape:** edit `vehicleShapes` in `lib/widgets/vehicle_3d/vehicle_shape.dart`, then run `dart run tool/virtual_garage/build_models.dart`.
- **Add a licensed model of a real car:** follow `3D_VEHICLE_ASSET_SPECIFICATIONS.md`, put the file in `assets/virtual_garage/models/` and add its entry to `library.json` with `coverage.kind = "vehicle"`. The generator rewrites `library.json`, so add such entries after running it. With many models, use the server instead.
- **Add a scene:** add an entry to `environments.json` and its name to `GarageStrings`.
- **Change the engine:** edit `tool/virtual_garage/engine/src`, run `npm ci`, then `npm run build`.
- **Turn on the server library:** `--dart-define=GARAGE_MODEL_API=true`, and `GARAGE_CDN_HOST` if files are on another host.

## 11. Not tested, and known limits

- **Android:** not built or run; Android builds are left to the project owner. `webview_flutter` needs Android 7.0 (API 24), which is already the project's minimum.
- **Real phones:** frame rate, heat and battery are unknown. Start with a mid-range Android phone; «أساسية» quality is the safe choice if it struggles.
- **With a connected car:** the garage sends no OBD requests by design, but it was not run during a live session.
- **Screen readers:** labels are in place; not tried with VoiceOver or TalkBack.
- iOS ends background pages to save memory. The app restores them on the next touch, which takes a few seconds.

## 12. Recommended next steps

1. Build for Android and try a mid-range phone.
2. Decide on a source for real-make models (§9) after legal advice.
3. Build the server part in the order given in the backend document.
