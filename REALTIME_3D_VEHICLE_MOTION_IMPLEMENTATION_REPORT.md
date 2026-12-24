# Real-time 3D vehicle motion — implementation report

Implements `REALTIME_3D_VEHICLE_MOTION.md` on top of the 3D Virtual Garage. Date: 2026-12-16.

## 1. Summary

When the real car moves, the model in the garage drives: wheels turn, the road and surroundings pass by, the body leans, and the speed follows the car's own readings. When the car stops, it stops. When data is lost, it slows to a stop and says so.

- Uses only speed and RPM readings the app already collects. **No new OBD request, no firmware change, no server change.**
- **Tested with isolated data only.** No real car or Freematics device was available (§7).
- Steering, gear, brake and lights are **not available** to the app, so they are shown as «غير متاح» and not imitated (§3).

## 2. How it works

```
Live Data service (existing, a reading about every 2 s)
   → VehicleMotionSample    what arrived, unchanged
   → VehicleMotionTracker   mode, target speed, time to reach it
   → GarageController       scene, camera, safety lock
   → Drive (engine)         60 frames a second between readings
```

**Smoothing.** The model's speed moves in a straight line from its current value to the newest reading, over the time between the last two readings (0.6–3.2 s). It never goes past the reading and never predicts. The cost is a delay of about one reading, 2 seconds on most cars.

**Wheels.** Each turns by distance ÷ tyre radius of the model, so wheels and road always agree. The real tyre size is not known to the app.

**Modes** (`MotionMode`):

| Mode | When | What is shown |
|---|---|---|
| `parked` | Speed 0, engine off | Garage, everything available |
| `idle` | Speed 0, RPM above 400 | Garage, slight shake that grows with RPM |
| `driving` | Speed 2 km/h or more | Road, driving camera, speed and RPM gauges |
| `speedUnavailable` | RPM arrives, speed does not | Still, and says so: it does not claim the car is parked |
| `disconnected` | No connection or no fresh reading | Slows down in 1.8 s, then stands still with a notice |

**Against flicker:** driving starts at 2 km/h and ends below 1; the engine counts as on above 400 RPM and off below 200. The road stays for 25 s after stopping (traffic lights), 4 s if the engine is switched off, 20 s after losing data.

**Stale readings:** a reading older than 2.5 collection intervals (5 to 12 s) no longer moves the car.

**Other cars:** nothing moves if the connected car's VIN does not match the selected vehicle. Switching vehicles starts from a clean state.

## 3. Parameters

| Parameter | State | Source |
|---|---|---|
| Speed | Used | PID `0D`, existing |
| RPM, engine running | Used | PID `0C`, existing |
| Acceleration, deceleration | Calculated | Two consecutive speed readings |
| Steering angle | Not available | No standard PID; the app has no source |
| Gear | Not available | Not in the app's PID catalogue |
| Brake pedal | Not available | No standard PID. Never guessed from falling speed |
| Headlights, taillights, signals, hazard, reverse | Not available | No standard PID |

**Update, 2026-12-17:** headlights, high beam, turn signals, brake light, doors, trunk and hood can now come from the car itself, with firmware 5.3.0 and a car that broadcasts them on CAN (`FIRMWARE_MODIFICATIONS.md` §55). They go through `VehicleMotionSample.body`. Not tested on a real car.

The app shows this list to the user with the live state of each («ما يصل من سيارتك»). The path for steering and lamps is ready: if a trusted source fills `VehicleMotionSample.steering` or `.lamps`, the model follows. Reverse lights also need a model that has them; the bundled ones do not.

The device has a motion sensor, but the app does not read it during live monitoring. Using it would need extra requests, so it was left out.

## 4. Features

- **Five driving scenes:** coast, highway, night city, desert, mountain. A 360° photo of a real place all round (since 2026-12-17), and a moving 3D road of photographed asphalt with markings and roadside objects that pass at the car's speed.
- **Cameras:** rear ¾, front ¾, side, chase, wheel, and cinematic (six slow shots).
- **Effects, one switch:** body tilt, suspension, engine shake, wheel and road blur. Described in the app as decoration, not measurements.
- **Settings** (tune button in the garage): follow my car, animated or still, scene, camera, cinematic, effects, quality. Saved on the phone.
- **Gauges** show the reading itself, not the smoothed speed.

**Limits of the effects:** motion blur covers the wheels and road surface, not the whole picture. Shadows are those of the car; roadside objects cast none. The road is always straight, because the app does not know the steering.

## 5. Safety

- Customizing and interacting stay locked while the car moves; open doors and hood close first.
- Touching the view, changing the camera from the driving panel and cinematic shots need «أنا راكب», asked again on every trip.
- The road is labelled as a simulation and not the real route.
- Nothing is sent to the car.
- The user's or system's «reduce motion» keeps the scene still and shows the numbers only. The app's automatic reduction while driving does not apply to the model, because its motion is the information.

## 6. Files

**New**

| File | Contents |
|---|---|
| `lib/services/vehicle_motion_tracker.dart` | `VehicleMotionTracker`, `VehicleMotionSample`, `VehicleMotion`, `MotionMode`, `MotionSignal` |
| `lib/services/demo_drive.dart` | `DemoDrive`, development builds only |
| `lib/widgets/virtual_garage/garage_motion_panel.dart` | `GarageMotionChip`, `GarageDriveCluster`, `showGarageSettings` |
| `tool/virtual_garage/engine/src/drive.js` | `Drive`: speed, wheels, body |
| `tool/virtual_garage/engine/src/road.js` | `Road`: road, roadside, wheel blur |
| `tool/virtual_garage/engine/test/drive.test.mjs` | 7 engine tests |
| `test/vehicle_motion_tracker_test.dart` | 12 tests |

**Changed**

| File | Change |
|---|---|
| `lib/controllers/garage_controller.dart` | Motion, scene switching, passenger lock |
| `lib/data/garage_store.dart`, `lib/models/garage_model.dart` | `GarageMotionSettings`, `GarageDriveCamera` |
| `lib/screens/virtual_garage_screen.dart` | Driving panel, status chip, notices |
| `lib/widgets/virtual_garage/garage_engine.dart`, `garage_strings.dart` | Motion command, text |
| `assets/virtual_garage/environments.json` | `driving` list |
| Engine `main.js`, `camera.js`, `environment.js`, `index.html` | Loop, cameras, road, fade |
| `test/virtual_garage_screen_test.dart`, `test/garage_logic_test.dart` | 15 new tests |

## 7. Tests

| What | Result |
|---|---|
| `flutter test -j 2` | **1262 passed** |
| Engine tests (`npm test`) | 7 passed |
| `flutter analyze lib test tool/virtual_garage` | No issues |

Covered with isolated data: accelerating, slowing, stopping, traffic-light stop, engine off, noisy readings, lost connection and return, stale readings, missing speed, switching vehicles, passenger lock, settings, phones without WebGL, reduce motion, and layouts from 320 px to tablet in both languages. Engine: wheel angle equals distance, the speed never passes a reading, the same result at 30, 60 and 120 frames.

**iOS simulator** (iPhone 17 Pro, debug build, demo drive): idle → accelerating → 91 km/h → braking → stop → data loss → stop. No errors in the log.

| Measure | Result |
|---|---|
| Frame rate, all five scenes and cinematic | 59 |
| Drawn per frame | 33,000–43,000 triangles, 84–101 calls |
| CPU | app about 5 %, page 7–9 %, GPU process 7–8 % |
| Page memory | about 200–240 MB, freed on leaving |
| At a standstill with the engine off, or without data | Nothing is drawn |

These are simulator numbers on a Mac. They do not show how a phone performs.

**Found and fixed on the way:** the engine drew every frame twice after a cinematic cut; automatic quality did not react on phones slower than 20 frames a second.

## 8. Needs a real car

1. The delay between the car and the model, and whether 2 seconds feels right.
2. K-Line cars, where readings come every 4 s, and the old firmware, every 5 s.
3. Data loss in real use, and returning after it.
4. Whether speeds of 1–2 km/h in a car park start the road too early.
5. Automatic fault scans, trip recording and notifications during a long drive with the garage open. The garage only reads, but this was not run together.
6. Frame rate, heat and battery on a mid-range Android phone.

## 9. Seeing it without a car

In a development build: «وضع القيادة» → tune button → «رحلة تجريبية (نسخة التطوير)». It plays a two-minute drive with a pause and a data loss. The data goes to the garage only: not to trips, the odometer, alerts or the server. The screen says it is demo data. The switch does not exist in release builds.

## 10. Adding a scene

Follow `tool/virtual_garage/README.md`, then add an entry to `driving` in `environments.json`, with `road`, `ground`, `fog` and `roadside`, and its name to `GarageStrings`. Roadside kinds: `post`, `rail`, `lamp`, `palm`, `pine`, `cactus`, `rock`, `tower`. Keep `fog.far` under 160, where the road ends.
