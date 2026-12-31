# Changelog

## [Unreleased] — Technical tools and connection log removed (2026-12-28)

- The "Technical tools" section is gone from Settings, with the manual ELM327 command box and its code.
- The "Recent connection log" card is gone from Device management too. Link statistics stay there and still update live.

## [Unreleased] — Smoother driving and faster start (2026-12-24)

- Saving sensor readings no longer freezes the screen while driving. Large data is encrypted and read in the background.
- The first screen appears sooner, and the health record loads once at start instead of twice.
- A scan saved while the health page was loading now appears at once. Changing cars during a score request no longer leaves the new car without a score.
- Measured on a Mac with a simulated car; not tried on a phone yet. See `PERFORMANCE_REPORT_2026-12-24.md`.

## [Unreleased] — Firmware 5.4.0: sleep, watchdog and verified clearing (2026-12-22)

- The device restarts by itself if it hangs, uses less power in standby, and goes into deep sleep when the car battery is low.
- Clearing fault codes now happens at once, after a new speed reading, and the device reports whether the car accepted it. The app explains a refusal.
- The device no longer contains the code that uploads data to the manufacturer's server.
- Slower values are read in turn without leaving the table.
- Built and tested on the host only; not flashed yet. See `FIRMWARE_MODIFICATIONS.md` §57.

## [Unreleased] — Firmware 5.3.1: no standby while the engine runs (2026-12-19)

- The device used to go into standby 3 minutes after the car stopped, even with the engine running. An engine at 400 rpm or more now keeps it awake.
- Engine off or ignition off: standby as before. No command changes; the app needs no update.
- Built and tested on the host only; not flashed yet. See `FIRMWARE_MODIFICATIONS.md` §56.

## [Unreleased] — Sign-in is mandatory (2026-12-17)

- The app opens only with an account (owner's decision). `--dart-define=AUTH_REQUIRED=false` builds the earlier optional version.
- People who used the app before accounts see on the sign-in screen that their car and records are safe on the phone, and that they should not delete the app.
- With a saved session the app still opens offline.

## [Unreleased] — Matched to the new server (2026-12-17)

- Follows `AUTHENTICATION_AND_FLEET_FRONTEND_CHANGES.md` and `LOGIN_FRONTEND_GUIDE.md` from the server team.
- **The live server now requires an account for every car and health request.** Without one the app keeps working with the data on the phone, and Home explains why nothing syncs, with a sign-in button.
- Cars saved before the account: the user picks their own by name, the app adds them to the account, then uploads the records that were waiting. Records refused before that are sent again. Nothing on the phone is deleted.
- Accounts managed by a fleet are not asked about the phone's cars, because the car would become the fleet owner's.
- Sleeping server: «جارٍ الاتصال بالخادم…» after 3 seconds and up to 90 seconds of waiting, instead of an error.
- Too many attempts: the button shows the time left. A wrong current password shows at its field. After a second code, the app suggests trying the next day.
- `404` with a code means "not available to this account"; without one, "not deployed".
- Fleet cars: maintenance and lost-connection alerts come from the server only. Leaving a fleet removes its chats from the phone.

## [Unreleased] — Accounts and fleet management (2026-12-17)

- Accounts: registration with an email code, sign-in, forgotten password, signed-in devices, sign out from all devices. Open from Settings.
- Fleet: create a fleet, add cars, create users and drivers, choose permissions, assign cars for a period, dashboard, map, alerts, reports with PDF, administrative log, and questions to the assistant about the whole fleet. Open from Tools → «الأسطول».
- **The server does not offer accounts or fleets yet**, so these screens say that the service is not available. No sample data is shown.
- Sign-in is optional. Without an account the app works as before. `--dart-define=AUTH_REQUIRED=true` will make it mandatory.
- Each account has its own data on the phone. Existing data moves into an account only if the user agrees.
- A car opened from a fleet is view only until the user confirms that the connected device is in it.
- The driver's phone can send the car's main values to the fleet, and its location only if the driver agrees.
- New package: `flutter_secure_storage`, for the session.
- The vehicle and fault-analysis clients now follow `HEALTH_API_BASE_URL` (`BE-2`, `AI-5`).
- Documents: `AUTHENTICATION_AND_FLEET_MANAGEMENT_IMPLEMENTATION_REPORT.md`, `AUTHENTICATION_AND_FLEET_MANAGEMENT_BACKEND_REQUIREMENTS.md`, `FLEET_ROLES_AND_PERMISSIONS.md`.

## [Unreleased] — Real doors and lights in Driving Mode (2026-12-17)

- When a door, the trunk or the hood of the real car is open, Driving Mode names it and opens it on the 3D car if the model has that part. Headlights, high beam, turn signals and brake light work the same way; parking brake and driver belt show as badges.
- Moving with a door open shows a warning.
- The app learns each signal from the car itself, once: close, open, close («أبواب سيارتي وأضواؤها», from the driving mode settings or the Interact panel). A signal that cannot be told apart from another is not shown.
- **Receive only.** Nothing is sent to the car.
- Needs firmware **5.3.0** (flashed to the owner's device on 2026-12-17) and a car that shares these states on the CAN pins of the OBD port. A car without CAN there, such as the Golf Mk4, cannot use it, and the app says so.
- Not tested with a real car.

## [Unreleased] — Tools order and a simpler faults screen (2026-12-17)

- Tools start from the left: Ask AI, Maintenance Center, Live Data, Vehicle Systems, Comprehensive Scan, Reports, Health, Trips, Baseline, then the rest.
- The faults screen shows faults only. Freeze frame, clearing codes and the PDF report were removed from it; they remain in the Comprehensive Scan.

## [Unreleased] — Switch above the Home cards (2026-12-17)

- A switch with «المقاييس», «حالة المركبة» and «الصيانة» sits above the three cards. Its highlight follows the swipe, and a tap opens the card. It replaces the three dots below the cards.

## [Unreleased] — Simpler session analysis (2026-12-17)

- Sessions tab: the notice at the top and the search by code are gone.
- Date, system and severity filters open from one icon. It shows how many are active, and results update at once.
- Sessions come five to a page, newest first. Selected sessions stay selected across pages.
- Session details show the status, warning lamp, odometer, codes and notes. Everything else is behind «عرض المزيد».
- The codes timeline before sending shows three codes, and the rest behind a button.
- Result cards show their title only until opened. A repair list with a safety item says so on the closed card.
- The server disclaimer and the app note moved to the top of the result, behind one button. PDF reports still include both.

## [Unreleased] — Driving mode tab and modern cars (2026-12-17)

- New bottom bar: Home, Tools, «وضع القيادة», Ask AI, Settings. The 3D car and the garage moved there from the Home card, which now shows the picture only.
- «الأعطال» and «الصحة» are tools in the Tools screen. The number of fault codes shows on the Tools icon.
- Modern cars: sedan, wagon and liftback; coupe; convertible; hatchback; SUV and crossover. The vehicle's type chooses the model. Pickup, minivan, van, bus and truck keep their own bodies, with new lights and wheels.
- Eleven real places from 360° photos, which also light the car and reflect in its paint. Roads have photographed asphalt and ground.
- **A trip ends as soon as the device disconnects.** If it reconnects with the engine running, a new trip starts.
- The 3D engine is released 90 seconds after leaving the tab, and comes back with the same look.
- Cars and places are free to use commercially. Their authors are credited in the app: driving mode settings, «مصادر السيارات والأماكن».
- Fixed: the road markings jumped once every 320 metres.
- Removed the unused 3D page, its «3D | الصورة» switch and its saved setting from the Home card.

## [Unreleased] — Shorter vehicle card (2026-12-16)

- The vehicle card on Home shows the picture and the odometer only. Year, VIN, specifications and the two record buttons are behind «عرض المزيد», folded by default.
- If the VIN does not match the connected car, the warning stays visible on that button.
- Fixed: parts that change size raised a layout error when motion is reduced, which the app does by itself while driving: foldable sections, the connection failure message, the VIN result and vehicle details when adding a vehicle, technical details of errors, and the assistant's send button.

## [Unreleased] — Live motion in the garage (2026-12-16)

- The 3D car drives when the real car drives: wheels, road and surroundings follow its speed, and stop when it stops. If data is lost, motion stops with a notice and resumes by itself.
- Five driving scenes, six cameras, speed and RPM gauges, and settings for all of it.
- Uses the readings the app already collects: no extra requests, no firmware or server change.
- Steering, gear, brake and lights do not reach the app; they are listed as not available and not imitated.
- While moving, the cameras are for passengers only and customizing stays locked.
- Tested with isolated data, not with a real car. Details: `REALTIME_3D_VEHICLE_MOTION_IMPLEMENTATION_REPORT.md`.

## [Unreleased] — 3D Virtual Garage (2026-12-16)

- Tapping the 3D car on Home opens «المرآب الافتراضي»: rotate, zoom, sit inside, open doors, hood and trunk, use the lights, and change paint, wheels, glass and interior. Nine scenes.
- Looks are previewed, then saved for each vehicle on this phone. They never change the vehicle's details.
- A health map shows faults and due maintenance on seven systems, from existing scans. Systems that were not scanned say so.
- Models show the body type, not the exact car. The app explains this and asks before the first display.
- Controls stop while the car is moving. Nothing is sent to the car.
- New dependency: `webview_flutter`. Adds about 2.5 MB (compressed).
- Not tested on Android or a real phone. Details: `3D_VIRTUAL_GARAGE_IMPLEMENTATION_REPORT.md`.

## [Unreleased] — 3D car view (2026-12-16)

- The vehicle card on Home now has two pages: a 3D model and the car's photo. Swipe between them, or tap «3D» / «الصورة». The last choice is remembered.
- The model shows the **body type** of the registered car (14 types, from the user's specifications or the catalogue), not the exact model, and the card says so. The photo page is unchanged.
- New page: drag to rotate, pinch to zoom, and pick the car's colour (12 paints or any colour). The colour is saved per vehicle on this phone only and is not sent to the server.
- Everything is drawn by the app itself: no subscription, no internet, no model files, no new package.
- Components: `UI_COMPONENT_REGISTRY.md`. Tests: `TEST_REPORT.md` Part 28.

## [Unreleased] — Appearance and colour customization (2026-12-16)

- New page «المظهر والتخصيص» in Settings: eight palettes, custom colours with a colour picker, light/dark/system mode, and a live preview before applying.
- The whole app follows the applied colours without a restart, and the choice is kept after closing the app.
- Fault, warning and healthy colours never change. A chosen colour that looks like the critical red is moved away from it, and colours are adjusted when needed to keep text readable.
- The original DriveScope look is still the default and is unchanged, except the freeze-frame icon on the Faults page, which was almost invisible in dark mode.
- Details: `THEME_CUSTOMIZATION_IMPLEMENTATION.md`, `TEST_REPORT.md` Part 27.

## [Unreleased] — One name for the assistant: «اسأل AI» (2026-12-16)

- The bottom tab, the tool card, the page title and every assistant button now say «اسأل AI» (English: "Ask AI").
- Buttons that ask about something specific (a scan, a freeze frame, a report, an analysis) keep that description for screen readers and on long press.

## [Unreleased] — Readable maintenance cards in assistant answers (2026-12-16)

- Cards show Maintenance Center names and phrases instead of server keys: «زيت الفرامل — متأخر 9,006 كم», «مستحق الآن • متبقٍ 390 كم», «آخر صيانة: 10 ديسمبر 2026». English follows the app language.
- Each date says what it is and has no time. A far due date is hidden when the item is already due by distance.
- Custom item names and unknown states are shown as received.

## [Unreleased] — Assistant answers: «إظهار المزيد» (2026-12-16)

- An answer now shows only its text, its fault and maintenance cards, and any data or error warning. «التفاصيل والأدلة», suggested actions, follow-up questions, severity and confidence, and the copy, share, regenerate and rating buttons wait behind «إظهار المزيد» («إظهار أقل» folds them).
- Critical answers, and answers to an explicit request for detail, open by themselves as before.
- The choice is kept while scrolling the conversation.

## [Unreleased] — Clear send button in the assistant chat (2026-12-16)

- Fixed: in light mode the send icon had the same colour as its button (`#222831` on `#222831`), so the button looked like an empty dark circle. It now uses the accent fill with a dark icon, like the Home assistant bar.
- While the message is on its way, the button widens and shows «جارٍ الإرسال…» with a progress ring. Once the assistant is working, only the ring stays. Tapping it still stops the request.
- New component `AssistantSendButton`. Details: `UI_COMPONENT_REGISTRY.md`, `TEST_REPORT.md` Part 24.

## [Unreleased] — Deleting a trip keeps the odometer (2026-12-16)

- Deleting a trip removes it and its route from the log only. The vehicle odometer does not change, whether the trip is deleted here, on another phone or by the server.
- Distances subtracted by earlier deletions come back, unless a confirmed odometer reading was entered after the trip.
- The delete dialog says the odometer does not change.
- The server still subtracts deleted trips; see `ODOMETER_SYNCHRONIZATION_BACKEND_REQUIREMENTS.md` §10.

## [Unreleased] — Trips and routes always recorded (2026-12-16)

- Trips: the «تسجيل تلقائي للرحلات» and «تسجيل مسار الرحلات» switches were removed. Both are always on, and a saved «off» from an older version is ignored.
- Recording starts when the device is connected and the engine is running.
- Fixed: after ending a trip by hand, the next drive could be missed if the connection dropped before the engine-off reading. A new connection now resumes automatic recording.
- «حذف كل المسارات» moved to the bottom of Trips. Routes still stay on the phone only.
- Details: `TRIP_ROUTE_AND_TELEMETRY_IMPLEMENTATION.md` §2 and §5, `TEST_REPORT.md` Part 22.

## [Unreleased] — Ended trips count as complete (2026-12-16)

- Every trip that ends with enough data is «رحلة مكتملة» with the green check, even after a lost connection, a disconnect or a closed app. Trips saved earlier as partial show the same way.
- Trips under 30 seconds or with fewer than 3 readings are still «بيانات غير كافية».
- Trip details: the explanation and reasons between «اسأل المساعد الذكي» and the readings were removed. Gaps, coverage and the end reason remain in the sections below.
- The odometer still marks distances with missing readings as less reliable.
- Details: `TRIP_ROUTE_AND_TELEMETRY_IMPLEMENTATION.md` §5, `TEST_REPORT.md` Part 21.

## [Unreleased] — Bluetooth auto-reconnect fixes (2026-12-15)

- Reconnects after the phone's Bluetooth is switched off and on (on Android it never did), and no longer gets stuck on «جارٍ إعادة الاتصال».
- Keeps trying after the 8 quick attempts: every 60 s with the status «غير متصل», so search and connect stay available. A user disconnect still stops everything.
- Reconnects when the link drops while the device is being set up.
- Retries at once when the user returns to the app.
- A device that is still booting is asked `VER?` up to 5 times instead of being treated as old v1 firmware.
- A link lost while a command is being written no longer raises an unhandled error.
- The disconnect notification now says the app reconnects by itself.
- No firmware change. Details: `TEST_REPORT.md` Part 20.

## [Unreleased] — Owner palette, accent #FFD369 (2026-12-13)

- Applied the owner's palette:
  - Background `#F5F5F5` / `#0D1117`.
  - Cards `#FFFFFF` / `#161B22`.
  - Secondary elements `#EEEEEE` / `#222831`.
  - Accent `#FFD369`.
  - Text `#222831` / `#EEEEEE`.
  - Secondary text `#626975` / `#9CA3AF`.
  - Borders `#E0E2E5` / `#30363D`.
- Welcome card: fill `#EEEEEE` (light) / `#222831` (dark), a `#FFD369` border, and a `#FFD369` connect button with dark text.
- Tool buttons: tool icon boxes (All Tools and Home quick tools) and «عرض المزيد» use `#FFD369` with a dark icon or text.
- Status colours are unchanged. Details: `DESIGN_SYSTEM.md`, `TEST_REPORT.md` Part 19.

## [Unreleased] — Yellow accent #FFDE42 and black-and-white interface (2026-12-13)

- `AppAccentColor` is now `#FFDE42`, with black text on it. The slate-blue neutrals became black, white and greys; status colours are unchanged. The welcome card is yellow with a black button. Details: `DESIGN_SYSTEM.md`, `TEST_REPORT.md` Part 18.

## [Unreleased] — Accent colour #22D3EE (2026-12-13)

- `AppAccentColor` changed from orange `#FE7743` to cyan `#22D3EE`. The pressed, container, foreground, control and border shades come from the same cyan family. All WCAG pairs pass (`TEST_REPORT.md` Part 17). No screen code changed.

## [Unreleased] — Concise fault cards and shorter AI answers (2026-12-11)

Scope: `AI_DIAGNOSTICS_AND_ASSISTANT_ENHANCEMENTS.md`. Design: `AI_DIAGNOSTICS_AND_ASSISTANT_IMPLEMENTATION.md`. Components: `UI_COMPONENT_REGISTRY.md`. Tests: `TEST_REPORT.md` Part 15 (§76–§80). Server work and Gemini prompts: `AI_DIAGNOSTICS_AND_ASSISTANT_BACKEND_REQUIREMENTS.md`.

Validation level:
- `flutter analyze lib test tool/dev_preview` clean.
- `flutter test` **1,042 passed, 0 failed** (981 + 61 new; 1 existing test updated for the required behaviour).
- iOS Simulator: scripted faults with simulated data, read from the log, no runtime errors.
- **No images, screenshots or recordings.** **Not tested with a real car, an Android phone or the production server.**

### Added
- `DiagnosticFaultCard`: one short card per fault and ECU, with the likely cause, suspected component, next step, repair, and when to replace.
- Built-in guidance for about 30 families of standard codes, so cards stay useful when the AI service is down.
- A short summary when faults may share one cause.
- Vehicle evidence (status, ECU, freeze frame, history) in the analysis request, without the VIN.
- «التفاصيل والأدلة» and «اشرح أكثر» in assistant answers.

### Changed
- The same code in two ECUs is now two cards.
- Fault status badges are neutral; colour shows severity only.
- Assistant answers show a short answer first. Safety warnings and fault codes are never folded away.
- Fault details open with a summary; the full explanation and lists are folded.
- Analysis is not requested again while the evidence is unchanged.

### Fixed
- A slow, older analysis could replace a newer one.

## [Unreleased] — Trip routes, trip telemetry, automatic finish and page information (2026-12-11)

Scope: `TRIP_ROUTE_AND_TELEMETRY_ENHANCEMENTS.md`. Design: `TRIP_ROUTE_AND_TELEMETRY_IMPLEMENTATION.md`. Components: `UI_COMPONENT_REGISTRY.md` (㊸–㊿). Tests: `TEST_REPORT.md` Part 14 (§71–§75). Server work: `TRIP_ROUTE_AND_TELEMETRY_BACKEND_REQUIREMENTS.md`.

Validation level:
- `flutter analyze lib test tool/dev_preview` clean.
- `flutter test` **981 passed, 0 failed** (878 + 103 new; 3 existing tests updated for required behaviour).
- iOS Simulator: scripted trip with simulated device replies, read from the log, no runtime errors.
- **Firmware unchanged and not flashed.** **No images, screenshots or recordings.** **Not tested with a real device, car or Android phone.**

### Added
- Trip route recording from the Freematics device's own location (existing Bluetooth commands), with the user's consent; off until turned on in Trips.
- «عرض المسار» / "View Route": the recorded route with start and end, zoom, pan and fit. Gaps are left empty.
- Optional OpenStreetMap street map behind the route, with separate consent and no new dependency.
- Start and end odometer, tank level before and after, fuel used and L/100 km in trip details, plus a data-completeness panel.
- `PageInformationButton`: explanations moved from the bottom of 10 pages into one button in the app bar.

### Changed
- A short Bluetooth dropout no longer ends a trip; 2 minutes without readings does. Disconnecting on purpose ends it at once.
- A trip now ends when the car stops answering (key off). Before, battery-only readings kept it open.
- The end odometer is now start + distance when the car does not report its own.
- The air-flow fuel estimate is no longer shown for diesel, electric or gas vehicles.
- Replies with coordinates are masked in the Bluetooth log.

## [Unreleased] — Smart Welcome Back and automatic odometer synchronization (2026-12-11)

Scope: `SMART_WELCOME_AND_ODOMETER_SYNCHRONIZATION.md`. Design: `ODOMETER_SYNCHRONIZATION_IMPLEMENTATION.md`. Components: `UI_COMPONENT_REGISTRY.md` (㉟–㊷). Tests: `TEST_REPORT.md` Part 13 (§66–§70). Server work: `ODOMETER_SYNCHRONIZATION_BACKEND_REQUIREMENTS.md`.

Validation level:
- `flutter analyze lib test tool/dev_preview` clean.
- `flutter test` **878 passed, 0 failed** (795 + 83 new; no existing test changed).
- iOS Simulator: scripted scenario with simulated data, read from the log, no runtime errors.
- **No images, screenshots or recordings.** **Not tested on a phone, Android, a real Freematics device or the production server.**

### Added
- Every completed, valid trip adds its distance to the vehicle's odometer exactly once (`OdometerSynchronizationService`), including after restarts, repeated events, late trips and offline use.
- Odometer update history and sync status in the Maintenance Center; a sync icon next to the Home odometer when something is waiting, failed or conflicting.
- Conflict handling: an automatic or server reading below a confirmed one is not applied without the user.
- Readings and trips from other devices are read from the existing endpoints.
- `SmartWelcomeBackCard` on Home after 48 hours away, with context-aware Arabic and English messages.

### Changed
- **Automatic trip recording is now on by default.** A choice already saved in Trips is kept.
- Lowering the odometer by more than 10 km in the existing dialog now asks for confirmation and a reason; values above 2,000,000 km are rejected.
- Deleting a trip subtracts its distance while it still counts, and the dialog says so. Trip details show what was added.
- Maintenance alerts say when the distance comes from an estimated odometer.
- Live ECU odometer readings are sent every 1 km or 10 min instead of every sample, so they cannot crowd trips out of the offline queue.
- The first launch also adds saved trips that ended after the last confirmed reading.

## [Unreleased] — Home tools, All Tools screen, Tools tab and accent color (2026-12-10)

Scope: `TOOLS_NAVIGATION_AND_ACCENT_COLOR_ENHANCEMENTS.md`. Components: `UI_COMPONENT_REGISTRY.md` (㉚–㉞, `AppAccentColor`). Color: `DESIGN_SYSTEM.md` §1.1a. Tests: `TEST_REPORT.md` Part 12 (§62–§65).

Validation level:
- `flutter analyze lib test tool/dev_preview` clean.
- `flutter test` **795 passed, 0 failed** (786 + 9 new; 2 existing tests updated for the new tab order and the second "View More").
- iOS Simulator: confirmed through the widget inspector (Home section with three tools, All Tools with 12) with no runtime errors.
- **No images, screenshots or recordings** (brief §11). **Not tested on a phone or Android.**

### Added
- `HomeQuickToolsSection` on Home: `ComprehensiveScanToolCard`, `MaintenanceCenterToolCard` and `TripsToolCard` (`QuickToolCard`), plus `ViewAllToolsButton` («عرض المزيد»), which switches to the Tools tab.
- `AllToolsScreen` showing all 12 existing tools (`ToolsHub` grid), and `ToolsNavigationTab` («الأدوات», grid icon) directly after Faults. One screen serves both entry points.
- `appTools()` / `AppToolEntry`: a single bilingual list of the 12 tools used by Home and the grid, so nothing is duplicated.
- `AppAccentColor`: the centralized vibrant accent **#FE7743**, researched on Color Hunt, with tokens (`accentColor`, `accentPressedColor`, `accentContainerColor`, `onAccentColor`, `accentForegroundColor`, `accentControlColor`/`onAccentControlColor`, `accentDisabledColor`/`onAccentDisabledColor`, `accentBorderColor`) and contrast verified in tests.
- Named tab indexes (`kFaultsTabIndex`, `kToolsTabIndex`, `kHealthTabIndex`, `kAssistantTabIndex`) and `openToolsTab()`; English labels for every tab.

### Changed
- The theme's action and selection components (filled/elevated buttons, FAB, switch, checkbox, radio, slider, navigation indicators and selected labels, tab indicator, selected segments and chips) use the accent instead of the slate `primary`.
  - The welcome «الاتصال بالجهاز» button, the quick AI send button, both "View More" buttons and the carousel's active indicator also use it.
  - `primary`, the semantic status colors and the dark surfaces are unchanged.
- Home no longer shows the full tools grid, and the «المزيد من الأدوات» expandable is gone; all 12 tools are in the Tools tab.
- Bottom navigation has six tabs. Below 64 pt per tab (e.g. 320 pt phones) only the selected label is shown.
- The health-score notification link now uses `openHealthTab` instead of index 2.

## [Unreleased] — Vehicle hero image, quick AI bar, History in header, AI tab (2026-12-10)

Scope: `HOME_SCREEN_AI_AND_NAVIGATION_ENHANCEMENTS.md`. Components: `UI_COMPONENT_REGISTRY.md` (㉑–㉙). Tests: `TEST_REPORT.md` Part 11 (§58–§61).

Validation level:
- `flutter analyze lib test tool/dev_preview` clean.
- `flutter test` **786 passed, 0 failed** (779 + 7 new; 1 existing test updated to the new navigation).
- iOS Simulator (development preview, simulated BLE). Each interaction was confirmed through the Flutter widget inspector, with no runtime errors:
  - the quick bar opens the existing conversation screen;
  - back returns to Home;
  - the AI tab builds on its first tap;
  - the header History button opens History.
- **No screenshots or video** (owner's instruction). **Not tested on a phone or on Android.**

### Added
- `QuickAIConversationBar`: a fixed «اسأل عن سيارتك...» / "Ask about your vehicle..." bar directly above the bottom navigation on Home, with sparkles icon, placeholder and arrow-up button (`QuickAIConversationIcon`, `QuickAIConversationInput`, `QuickAIConversationButton`) and a press scale.
  - A tap starts a new conversation for the selected vehicle (`assistant.prepare`) and opens the **existing** `AssistantConversationScreen` with a rise-and-fade transition, focusing the composer once the transition ends.
  - With no vehicle selected, it opens the AI tab.
  - There is no typing on Home itself, so nothing can be lost or duplicated, and Home needs no keyboard handling.
  - No new AI service; the backend-based AI architecture is unchanged.
- `AINavigationTab`: «المساعد الذكي» / "AI Assistant" with a sparkles icon replaces «السجل» at tab 3. It shows the existing `VehicleAssistantScreen`, built **on first visit only**, so no backend requests are made at startup. `openAssistantTab()` selects it from anywhere.
- `HeaderHistoryButton`: History moved to the Home app bar next to the bell. It opens the existing `HistoryScreen`; the screen, its data and services are unchanged.
- `VehicleHeroImage` and `VehicleHeroImageContainer`: the hero photo is taller.
  - It is sized responsively at 3:2 (was 16:9), clamped between 200 pt and 40 % of the screen height (380 pt max), and size changes animate.
  - Custom and API images, overlays and buttons are unchanged.
- `AssistantConversationScreen(autofocus:)`: an optional parameter, off by default.
- Selected bottom-navigation icons pop gently (0.82 → 1) with the existing indicator animation; not under Reduced Motion.

## [Unreleased] — Home vehicle overview carousel (2026-12-10)

Scope: `HOME_SCREEN_VEHICLE_OVERVIEW_CAROUSEL.md`. Component names: `UI_COMPONENT_REGISTRY.md` (new). Tests: `TEST_REPORT.md` Part 10 (§54–§57).

Validation level:
- `flutter analyze lib test tool/dev_preview` clean.
- `flutter test` **779 passed, 0 failed** (772 + 7 new).
- iOS Simulator: a smoke run with scrolling and swipes, and **no runtime errors** in the Flutter inspector or the system log. At the owner's request **no screenshots or video** were captured, so visual checks were not done on device; layout and behavior are covered by widget tests. **Not tested with a real dongle or Android.**

### Added
- `VehicleOverviewCarousel` below the vehicle card. It has three swipeable pages: favorite gauges, vehicle status, and maintenance.
  - Pages snap. Neighboring pages scale to 94 % and fade while moving. The height follows the swipe between pages.
  - The `VehicleOverviewPageIndicator` is animated and tappable.
  - There is no auto-rotation. Reduced Motion is respected.
- `FavoriteLiveGaugesPage` shows the Live Data favorites with Live Data's own gauge, using the centralized live collection only (no new polling, timers or subscriptions).
  - States: live, «قديمة» (stale), «آخر قراءة» (last reading: previous session or collection stopped), and «غير متاحة» (unavailable).
  - Includes `FavoriteGaugesEmptyState` and `OpenLiveDataButton`.
- `MaintenanceOverviewPage` uses the Maintenance Center's own classification.
  - `OverdueMaintenanceSummary` covers overdue and due-now; `UpcomingMaintenanceSummary` and `HealthyMaintenanceSummary` follow.
  - Items with "not enough data" are never counted as healthy.
  - `MaintenanceItemCard` shows up to 3 items, overdue first, with progress only when it was calculated.
  - `ViewMoreMaintenanceButton` («عرض المزيد») opens the existing center.
  - Data from another vehicle is never shown.
- Shared helpers, instead of duplicated logic:
  - `FavoriteSensorGaugeCard` and `LiveDataScreen.orderedFavorites` in `live_data_screen.dart`;
  - `maintenanceStateColor`, `maintenanceStateIcon`, `maintenanceCategoryIcon` and `maintenanceRemainingText` (Arabic and English) in `maintenance_center_screen.dart`.
- `UI_COMPONENT_REGISTRY.md` documents the home components by technical name.

### Changed
- `VehicleHealthStatusPage` reuses `VehicleOverviewCard` unchanged, except:
  - The «تفاصيل الاتصال والفحص» expandable is removed from Home (§6; the owner chose to remove only this one). Its data stays in Device Management, History and Baseline.
  - Stat labels shrink with an ellipsis, fixing an overflow on 320 pt phones found by the new tests.
- «الفحص الشامل» stays in Tools, by the owner's choice.
- The Live Data screen shares the favorites ordering helper.
- A favorite with no value now says «غير متاحة — لا جمع حي الآن» when live collection is off, instead of «لم يُقرأ بعد».

## [Unreleased] — Home screen hero card and connection transition (2026-12-10)

Scope: `HOME_SCREEN_HERO_CARD_REDESIGN.md`. Tests: `TEST_REPORT.md` Part 9 (§49–§53).

Validation level:
- `flutter analyze lib test tool/dev_preview` clean. The 8 whole-project findings are still the pre-existing ones in the untracked `video_production/` folder.
- `flutter test` **772 passed, 0 failed** (764 before plus 8 new; 5 existing tests updated to the new copy and layout, see TEST_REPORT §51).
- Ran on the **iOS Simulator** (iPhone 17 Pro and iPad mini, iOS 26.5) through a development-only preview with a **simulated** Bluetooth service. **Not tested with a real dongle, car or Android device.**

### Changed
- **Home header**: the connection badge shows the real lifecycle, localized: disconnected, searching/connecting/reconnecting, connection failed, connected. When Bluetooth is connected but the ECU does not answer (`VehicleLinkState.noResponse`/`standby`), it says "الجهاز متصل" / "Device connected" in the warning tone instead of claiming the vehicle is ready.
- **Welcome card** (only while not connected): compact title, one-line explanation and a "الاتصال بالجهاز" / "Connect to Device" button.
  - The button uses the existing flow: `reconnectLastDevice()` when a device is known, otherwise the Device Management pairing screen.
  - While a request runs it shows the real connecting state and is disabled, so duplicate requests are impossible.
  - On failure it shows a localized message and changes to "إعادة المحاولة" / "Retry".
  - "إدارة الأجهزة" / "Manage devices" keeps the old entry point to Device Management.
- **Vehicle card is now a full-bleed hero card**:
  - edge-to-edge photo (existing custom/default/fallback image pipeline);
  - bottom gradient for readability;
  - nickname and make/model over the image (bottom-start: right in Arabic, left in English);
  - square translucent "switch vehicle" and "edit photo" buttons (top-end; 40 pt visual, 48 pt touch target, press scale).
- Below the image:
  - year and odometer as two equal tiles, with values emphasized;
  - full-width VIN (always LTR) with a copy button that turns into a check mark;
  - a wrapping spec line `4 cyl · 2.0L · fuel · transmission · drive` (engine code included when recorded), with Latin parts kept LTR inside Arabic;
  - the Health History and Diagnostic History buttons, unchanged.
- **Connection transition** (~350 ms): see `ANIMATION_GUIDELINES.md` → Home connection transition.

### Added
- `lib/screens/home_widgets/home_connection.dart`: phase derivation, Arabic/English strings, header badge, collapse slot, overlay flight layer, badge pulse.
- `AppMotion.move` curve token.
- Optional, backward-compatible parameters:
  - `StatusPill`: `label`, `color`, `semanticsLabel`;
  - `VehicleImageCard`: `borderRadius`, `defaultImageFit`, `foreground`, `badgesOnTop`, plus English badge labels.
- `tool/dev_preview/home_hero_preview.dart`: a **development-only** entrypoint, never imported by `lib/`. It provides a simulated BLE service, a mocked backend client (no data reaches the production API) and a DEV panel for connection states, language, theme, reduced motion and ×5 slow motion.
- `test/home_hero_card_test.dart` (8 tests).
- Simulator captures in `docs/screenshots/home_hero_card/`.

### Notes
- English: the app has no app-wide language switch (locale fixed to Arabic in `main.dart`). The new home strings follow the existing per-file `_Strings` pattern and render in English whenever the locale is `en`. Adding a user-facing language switch is a separate decision.
- When the device is connected, the old contextual hero actions ("عرض الأعطال", "فحص شامل") no longer appear on Home, because the brief removes the card once connected. Both stay reachable from the Faults tab and the Tools hub.
- The brand-logo tile is no longer part of the home vehicle card (the brief's layout has none). `VehicleBrandLogo` is unchanged and still used elsewhere.

## [Unreleased] — Vehicle catalog expansion, VIN decoding and new Add Vehicle flow (2026-12-07)

Scope: `VEHICLE_CATALOG_EXPANSION_REQUIREMENTS.md`. Details:
- `VEHICLE_CATALOG_IMPLEMENTATION.md`
- Backend contract: `VEHICLE_CATALOG_BACKEND_REQUIREMENTS.md`
- Tests: `TEST_REPORT.md` Part 8 (§43–§48)

Validation level:
- `flutter analyze lib test tool` clean. The 8 findings of a whole-project `flutter analyze` are all in the untracked `video_production/` folder from earlier work and were left untouched;
- `flutter test` **764 passed, 0 failed** (691 before, plus 73 new; 1 existing test adjusted, see TEST_REPORT §45);
- catalog build: 0 errors, 0 warnings.

Device, ECU, NHTSA, Commons and backend are **simulated** in the tests. **Not tested on a phone, a car or the deployed backend, and no APK/iOS build was produced.** The catalog content was written with AI assistance and validated structurally only (see Coverage limitations). No firmware change. No new package dependency.

### Added
- **Offline vehicle catalog** (`assets/vehicle_catalog/catalog.json`), generated from human-readable sources in `tool/vehicle_catalog/source/*.vdsl` by `tool/vehicle_catalog/build_catalog.dart`. The build validates codes, years, duplicate names and aliases, and logo slugs.
  - Content: 157 manufacturers, 1,938 models, 2,015 generations, 8,790 engine options, 628 generations with trims, 280 VIN WMI codes. The JSON is 1.6 MB (about 200 KB compressed) and parses in about 50–90 ms on the development Mac.
  - Covers German, Japanese, Korean, American, French, Italian, British, Chinese and other manufacturers, focused on what is sold in Libya, North Africa and the GCC.
  - Includes petrol, diesel, hybrid, plug-in hybrid, range-extender and electric powertrains.
  - Arabic names and aliases for brands and popular models.
- **VIN decoding** (`VinDecoder`):
  - offline: WMI table (280 codes), plant country, ISO 3779 check digit, model year (North-American rule);
  - NHTSA vPIC: automatic for North-American VINs, on request otherwise. Only the VIN is sent, and results are cached for 180 days.
  - Results are suggestions: they fill empty fields only, "تطبيق على الحقول" (apply to fields) overwrites deliberately, and a failed decode never blocks registration.
- **New Add Vehicle workflow**, steps 1–9: manufacturer → model → year → generation/trim → engine → fuel → transmission (plus body, drive and market) → VIN → confirm.
  - Searchable manufacturer list with logos and three sections: frequently selected, popular in Libya, and A–Z.
  - Model lists filtered by manufacturer; years filtered by model.
  - Manual entry at every step, normalised and matched to the catalog first. "vw" becomes Volkswagen, so no duplicate brands are created.
  - NHTSA model lookup for US imports.
  - Confirmation notices: diagnostic support is detected from the car, never assumed from the model.
- **Vehicle specifications** (`VehicleSpecs`) stored per vehicle (`VehicleSpecStore`), shown on the vehicle card, editable afterwards ("المواصفات" tile), and included in the PDF report and the AI assistant header.
  - Synced through the outbox (kind `vehicleSpecs`) to the proposed `PUT /api/vehicles/:id/specs/`. Until that endpoint exists the specs stay local and are retried every 24 h.
- `VehicleCatalog`:
  - loading with an isolate parse and a seed fallback;
  - alias, Arabic and make-prefixed name resolution;
  - `popular()` and frequently-selected tracking;
  - `onlineModels()` (NHTSA, cached 30 days);
  - `logoSlugFor()`.

### Changed
- `VehicleCatalog` is the extended data service. Its static lists (`makes`, `modelsByMake`, `modelsFor`, `years`) and the OBD year rule are **kept** and merged into the full catalog, so no existing make or model is lost.
- Registration no longer rejects a make or model that is missing from the lists. The vehicle name defaults to "Make Model" when left empty. The `POST /api/vehicles/` payload is **unchanged**.
- `VehicleImageService`:
  - a Commons result must name the same make and model in its title, otherwise nothing is shown rather than an unrelated car;
  - `exactMatch` is set only when the title names the year (±1) or the generation, and other images are labelled "صورة توضيحية للطراز" (illustrative image of the model);
  - lookups use the generation when it is known;
  - lookups are cached for 30 days. Custom images are untouched.
- `VehicleLogoService`: slug-based lookup (`logoForSlug`, `cachedSlug`) so catalog brands use verified logos (GAC, BAIC, Range Rover). At most 48 logos are persisted (was 24).
- `VehicleBrandLogo` resolves the slug in this order: explicit slug → catalog → name rule.
- `VehicleImageCard` takes a `generation`.
- The health profile's make, model and year now come from the registered vehicle when one is selected (previously only from the legacy local selection).
- Optional `specs` fields:
  - `Vehicle` and `VehicleDetailsRecord` gained an optional `specs`, and old JSON loads unchanged;
  - `AppController` gained `vehicleSpecStore`, `vehicleCatalog`, `vinDecoder` (injectable) and `updateVehicleSpecs()`;
  - `saveVehicleDetails` gained an optional `specs` argument.
- `VehiclePickerField` and `VehicleYearPickerField` gained an optional `leading`, `onTap`, `badge` and `subtitle`. `showVehicleItemPickerSheet` adds the rich sectioned picker, and the string API is unchanged.

### Fixed (found by the new tests before release)
- A self-awaiting future in the VIN lookup de-duplication (`whenComplete(() => map.remove(...))` returned the future itself), so every online decode hung.
- Double URL encoding of multi-word makes in the NHTSA model lookup (`Land%2520Rover`).
- Picker section headers overflowed on narrow screens.
- The manual-entry dialogs disposed their text controllers while still animating out.

## [Unreleased] — Automatic live data collection and sensor anomaly detection (2026-12-07)

Scope: `AUTOMATIC_LIVE_DATA_AND_ANOMALY_DETECTION.md`. Details:
- `AUTOMATIC_LIVE_DATA_COLLECTION_IMPLEMENTATION.md`
- `SENSOR_ANOMALY_DETECTION.md`
- Backend contract: `LIVE_DATA_MONITORING_BACKEND_REQUIREMENTS.md`

Validation level:
- `flutter analyze` clean;
- `flutter test` **691 passed, 0 failed** (658 before, plus 33 new; 3 existing test files adjusted to the new automatic behaviour, see TEST_REPORT §39).

The device, ECU and backend are **simulated** in the tests. **Not tested on a phone, the device, a car or the backend, and no APK/iOS build was produced.** No firmware change. Gemini is not called by the app.

### Fixed
- **Live data only flowed while the Live Data screen (or its Start button) had turned it on.** Alerts used a second, smaller sensor reader with a different PID list.
  - **Cause:** `_liveEnabled` was only set by `toggleLive`, the live poller was a separate `Timer.periodic`, and the monitor had its own duplicate sampler.
  - **Fix:** one collector (`VehicleMonitor.sensorTick → AppController._liveTick`) that starts automatically with the monitoring lifecycle after real ECU communication. The screen is now a view only.
- `VehicleMonitor.sensorTick`/`dtcTick` dropped a pending timer reference without cancelling it when called while a timer was pending (an orphan timer that `dispose()` could not reach). Both now cancel it first.

### Added
- **Automatic live data collection:**
  - starts after BLE plus **ECU** communication (adapter voltage alone does not count); no Start button;
  - PID discovery is retried every 15 s;
  - adaptive period: v2 CAN 2 s / non-CAN 4 s / legacy 5 s, doubled in the background;
  - safety PIDs (load, coolant, rpm, speed, module voltage, oil temperature) every tick; fuel level, fuel / rail pressure, barometric and ambient promoted to medium;
  - unsupported PIDs never requested; declared-but-silent PIDs paused 5 → 30 min;
  - low BLE priority, so user commands and the 60 s DTC scan go first.
- **Calculated values** are labelled "محسوب" (calculated): manifold relative pressure (`boost_kpa` = MAP − barometric). No estimated values.
- **New anomaly rules:**
  - lean / rich fuel trims (warm, idle / cruise only);
  - thermostat (no warm-up after 15 min);
  - MAF ≈ 0 while running (relationship);
  - unstable fuel pressure at warm idle;
  - frozen values while rpm changes;
  - gradual drift against the frozen baseline reference (≥ 2 days, ≥ 100 samples).
- **Anomaly lifecycle and history** (`SensorAnomalyTracker`):
  - potential → confirmed → persistent (5 min) → escalated → recovered;
  - one record per episode, with min / max / average and related DTCs;
  - 100 per vehicle, persisted;
  - synced on events (≤ 1 per min while open) through the existing outbox.
- **Sensor status** on every Live Data tile (icon plus text, not colour alone). The sensor sheet adds the open anomaly (deviation, duration, condition, related DTCs, a link to the alert), anomaly history and the "النطاق المتوقع" (Expected range) with its source.
- **Threshold sources:** user > manufacturer > AI-suggested > generic.
  - AI ranges come from the backend (server-side Gemini) at most every 30 days and only without manufacturer data.
  - They are clamped on the phone, so they cannot relax critical safety limits.
- **DTC ↔ sensor equivalence** (`kDtcSensorConditions`): a sensor alert and a DTC alert for the same problem no longer ring twice (`related-condition-active`).
- **Backend client:** `upsertSensorAnomaly`, `getSensorAnomalies`, `suggestSensorReference`; outbox kind `sensorAnomaly`.

### Changed
- The "Sensor monitoring" preference is now "جمع البيانات الحية تلقائياً" (Collect live data automatically). The same stored field (`sensorMonitoring`) is also driven by the Live Data screen switch, and it persists.
- `toggleLive` (Health screen, recording) sets that preference instead of starting a private timer.
- `VehicleNotification` adds the optional `anomaly` and `relatedConditionKeys` (old stored data still loads).
- `VehicleMonitorPort.livePollingActive` was removed: there is no second poller to defer to. `VehicleMonitor` gains `sensorIntervalOf` and `collectNow`.
- `MonitoringSettings.update()` completes synchronously once loaded.
- `LiveValue` history grew from 150 to 300 points, so charts keep about 10 minutes at a 2 s cadence.
- `dart format` was run on the edited formatter-clean files only. `health_backend_api.dart` and `pending_submission_queue.dart` received insertions only.

## [Unreleased] — Automatic vehicle monitoring, smart alerts and custom vehicle images (2026-12-06)

Scope: `AUTOMATIC_VEHICLE_MONITORING_AND_SMART_ALERTS.md`. Details: `VEHICLE_MONITORING_IMPLEMENTATION.md`. Backend contract: `VEHICLE_MONITORING_BACKEND_REQUIREMENTS.md`.

Validation level:
- `flutter analyze` clean;
- `flutter test` **658 passed, 0 failed** (579 existing, unchanged, plus 79 new).

The device, ECU, backend, OS notifications, camera and gallery are **simulated** in the tests. **Not tested on a phone, the device, a car or the backend, and no APK/iOS build was produced.** No firmware change. Nothing deleted.

### Added
- **Automatic fault scan:**
  - runs every 60 s while connected and the car responds (first scan 15 s after connecting);
  - reads confirmed, pending and permanent codes on firmware v2, stored codes on legacy firmware;
  - a session is saved to health history (with odometer) and sent to the backend **only when something changed**: new, cleared, or pending → confirmed → permanent;
  - suspends on disconnection, ECU silence or a VIN mismatch, and resumes automatically;
  - never overlaps itself and yields to user commands (low BLE priority);
  - `VehicleMonitor`, `dtc_change_detector.dart`.
- **On-device critical fault classification** (`DtcAlertClassifier`):
  - `P0217`, `P0218` and `P0524` are critical; misfires, oil-pressure sensor, fuel pressure, system voltage, crank/cam sensors, network, airbag and ABS codes are high;
  - alerts show the affected system, a recommendation and the odometer;
  - they ring immediately, without waiting for the backend or Gemini.
- **New live alert rules:**
  - coolant above normal / high / critical / rising fast;
  - critical resting voltage;
  - charging fluctuation (ignores engine start and smart alternators);
  - low and critical fuel (configurable);
  - abnormal fuel drop;
  - oil temperature high / critical;
  - over-rev; high and unstable idle;
  - fuel pressure reported zero;
  - coolant sensor stuck at −40 °C;
  - deviation from this car's own baseline;
  - implausible readings.
  - Rules run only for values the car reports.
- **Smarter notification handling:**
  - no repeats while a condition persists, except when it escalates;
  - hysteresis and confirmed recovery ("condition cleared at …");
  - critical alerts stay visible (ongoing OS notification, banner on every screen, sticky panel) until resolved or acknowledged;
  - configurable reminders (5–30 min, max 3).
- **Device notifications** with two distinct sounds (critical / warning), vibration patterns, an "Acknowledge" action, and taps that open the fault or sensor directly (`flutter_local_notifications`).
- **Background monitoring on Android:**
  - a `connectedDevice` foreground service with a partial wake lock;
  - stops on intentional disconnect, when the app is swiped away, or after 10 min disconnected.
  - On iOS the status honestly reports "background monitoring unavailable".
- **Monitoring status** (active / paused / vehicle disconnected / Bluetooth disconnected / background unavailable), derived from real activity. Shown on home, in the notification center, in Settings and in the Android notification.
- **New "المراقبة والتنبيهات" (Monitoring & alerts) settings screen:**
  - auto-scan, sensors and background toggles;
  - device notifications with permission state;
  - sound, vibration, minimum severity, reminders;
  - per-vehicle thresholds within safe bounds.
- **Notification center:**
  - filters by vehicle, severity, category and date;
  - cards show vehicle, DTC, sensor value, system, odometer, recommendation, and resolved/acknowledged state;
  - a sticky critical panel and a monitoring status strip.
- **Custom vehicle image:**
  - an edit button on the vehicle card opens gallery / camera / restore default;
  - crop (16:9), zoom, pan, rotate and preview;
  - EXIF/GPS stripped; JPEG ≤ 1280×720, ≤ 600 KB;
  - stored privately per vehicle and survives restarts;
  - synced to the backend with SHA-256 verification;
  - the default API image is preserved and only overridden for display.
- **Backend client:** notification create, bulk state, preferences, vehicle thresholds, and image get/put/delete/download. All writes go through the existing outbox (5 new kinds).

### Changed
- `LiveAlertEvaluator`:
  - adds `evaluateDetailed` (candidates + recovered) and per-vehicle `thresholdsFor`;
  - `evaluate()` and the existing four rules behave as before.
- `NotificationCenter` adds:
  - `posted` and `changed` streams;
  - `resolveCondition`, `acknowledge`, `activeCritical`, `byId`;
  - active-condition suppression for notifications that carry a `conditionKey`.
- `VehicleNotification`:
  - 3 new types (`lowFuel`, `highOilTemp`, `faultStatusChanged`);
  - categories;
  - optional fields `conditionKey, dtcCode, system, recommendation, sensorValue, sensorUnit, odometerKm, acknowledgedAt, resolvedAt, resolutionNote` (old stored data still loads).
- `AlertThresholds` gains new limits, `toJson`/`fromJson` with range and ordering validation, and `copyWith`.
- `DiagnosticScanService.readDtcsQuick` takes an optional `priority`; the default is unchanged.
- `AppController`:
  - `_persistDtcScan` returns the saved session and updates the change-detection snapshot;
  - local critical classification now applies to every scan path;
  - the scan upload payload is shared by one helper.
- `HealthAnalysisEngine` delegates its code→system mapping to `dtc_classifier.dart`. The mapping was moved verbatim, so behaviour is identical.
- `VehicleImageCard`: the custom image takes priority, with an optional edit button and one shared default-image lookup cache.
- `dart format` was run on the edited formatter-clean files only. `health_backend_api.dart` and `pending_submission_queue.dart` (not formatter-clean before) received insertions only.

### Platform
- **Dependencies added:**
  - `flutter_local_notifications`, `flutter_foreground_task`, `image_picker`, `path_provider`;
  - `image` and `crypto` (already transitive);
  - dev: `fake_async`.
- **Android:**
  - notification, vibrate, foreground-service (`connectedDevice`) and wake-lock permissions;
  - foreground service declaration;
  - `RECEIVE_BOOT_COMPLETED` removed;
  - core library desugaring;
  - sounds, `keep.xml` and a notification icon.
- **iOS:**
  - camera and photo usage strings;
  - `UNUserNotificationCenter` delegate in `AppDelegate`.

## [Unreleased] — Add vehicle: VIN button fix, odometer read and manual entry (2026-12-06)

Validation level: `flutter analyze` clean; `flutter test` 579 passed, 0 failed. Device and car responses are **simulated** in the tests. **Not tested on a phone, the device or a car.**

### Fixed
- **"قراءة VIN من الجهاز" (Read VIN from device) in Add vehicle often returned nothing.**
  - **Cause:** the button only sent the firmware's `VIN` command. That command returns a copy the device reads once at start-up, and only if it reached the car's ECU at that moment, so it answers `N/A` whenever the ignition is switched on after the device starts. The full diagnostic scan already fell back to asking the ECU (`OBD 0902`); the Add vehicle button did not.
  - **Fix:** the button now uses the same fallback. Both use one shared helper, `DiagnosticScanService.readVinFromEcu()`. No firmware change.
- **Failures now say why and what to do**, instead of the generic "could not read automatically". The reasons covered are: phone not connected over Bluetooth; device busy; device not connected to the car's ECU; the car does not provide the VIN over OBD (common on older cars); timeout; old firmware. Each message also offers manual entry (`vehicleReadFailureMessage` in `lib/screens/diagnostic_common.dart`).

### Added
- **Odometer in Add vehicle** (optional):
  - a field for manual entry (accepts Arabic-Indic digits and separators);
  - a "قراءة العداد من السيارة" (Read odometer from car) button.
  - The reading is saved for the new vehicle with its source (ECU or manual) and queued for the backend like other odometer readings, without switching the active vehicle.
  - No such read button existed anywhere in the app before. The odometer was only recorded automatically from live data, or entered manually in the Maintenance center.
- **The Maintenance center's "update odometer" dialog** gets the same read button when opened inside the app, and saves the reading's source.
- **Odometer source:** only the real odometer, PID 01A6. Many cars, especially older ones, do not provide it, and then the app asks for manual entry. PID 31 (distance since codes were cleared) is never used as the odometer.

### Changed
- `AppController.readVinForRegistration()` keeps its signature. The new `lastVehicleReadError` getter holds the failure reason.
- New in `AppController`: `readOdometerFromVehicle()` and `recordVehicleOdometer()`.
- New in `MaintenanceCenterController`: `recordOdometerFor()`.
- New: `parseLocalizedNumber()` in `models/odometer.dart`. The Maintenance center's `_parseNumber` now delegates to it; nothing was removed.
- `test/widget_test.dart` "اختيار المركبة متاح دون اتصال BLE" now expects the specific Bluetooth message instead of the old generic one, and centres the button before tapping it (the form is longer).
- `dart format` was run on the 7 changed `lib/` files, so some untouched lines in them were re-wrapped. There is no behaviour change.

## [Unreleased] — UI/UX redesign, design system and animations (2026-12-05)

Scope: `UI_UX_REDESIGN_AND_ANIMATION_REQUIREMENTS.md`. Audit: `UI_UX_AUDIT.md`. Details: `UI_UX_IMPROVEMENTS.md`. Standards: `DESIGN_SYSTEM.md`, `ANIMATION_GUIDELINES.md`.

Validation level:
- `flutter analyze` clean;
- `flutter test` 555 passed (526 existing plus 29 new; 4 existing test files adjusted to scroll or to expect the readable dark-mode green, see `TEST_REPORT.md` §27).

**Not yet checked on a phone, the Freematics device or a vehicle.** No firmware change and no new dependency. Bluetooth/OBD communication, the scan service, backend APIs and AI logic are unchanged.

### Added
- **Design tokens** `lib/theme/app_tokens.dart`: spacing, radius, type scale, sizes, elevation, breakpoints. They are exported through `app_colors.dart`.
- **Dark-mode semantic colours** (≥ 4.5:1, tested), `info`/`maintenance`/`accent` tones, and `StatusTone` (colour + icon + label).
- **Animation system** in `app_motion.dart`:
  - duration and curve tokens;
  - `AnimatedNumber`, `AnimatedProgressBar`, `ScoreRing`, `MotionSwitcher`, `MotionExpandable`, `PulseDot`, `ScanPulse`, `SuccessCheck`, shimmer skeletons (`SkeletonList`);
  - optional haptics.
- **One motion policy** (`AppPolicies` in `main.dart`): animations are reduced when the OS setting is on, the new in-app option is on, **or the vehicle is moving** (fresh speed ≥ 5 km/h). Text scale is capped at 1.6×, and very wide screens get a centred 1100 px column.
- Settings: "تقليل الحركة" and "الاهتزاز اللمسي".
- Shared UI:
  - `FriendlyError` (plain-language errors, technical details on demand);
  - `EmptyState.kind` with 10 state presets;
  - `confirmAction`, `confirmDisconnect`, `showFeedback`;
  - `AdaptiveTileGrid`, `ActionTile`;
  - `SeverityTag`, `severityToneOf`.
- Navigation: a side rail at ≥ 840 px; Android back returns to Home from other tabs; re-tapping a tab scrolls it to the top; leaving the scanner during a scan asks first.
- Dashboard status hero with one context-specific action; tappable health/fault/maintenance/alert summary.
- Fault details with progressive disclosure: plain meaning and severity first; collapsible causes, symptoms, steps and solutions; then technical details (ECU state, matching freeze frame, raw service fields).
- Live data: touch selection of the nearest real reading on charts, plus a labelled mean line. The gauge arc glides while the number stays exact.
- Baseline deviation marker; maintenance summary strip; reports grouped into categories; "compare sessions" shortcut from the server history.
- Bluetooth off / permission required / unavailable states with recovery buttons.
- `test/ui_design_system_test.dart` (29 tests).

### Changed
- About 505 literal font sizes and 56 radii in screens and widgets now use tokens. Text below 11 px rose to the readable scale (axis ticks stay at 10 px).
- The theme covers every Material component used. Buttons and icon buttons have 48 px targets and no fixed heights that clipped labels.
- Loading uses skeletons instead of full-screen spinners. Errors show plain language first, with retry.
- Scan progress counts **completed** steps (it no longer shows 100 % while the last step is still running).
- Health, server score, maintenance and baseline indicators animate from the previous real value to the new one. `null` stays "—" or "not declared".
- The assistant's "service not available" text is written for users (no HTTP codes or file names).
- Status chips always carry an icon and text. Connection steps show state icons and screen-reader labels.
- For contrast, light-mode `AppColors.warning` → `#9A6414`, `error` → `#B84A4A`, `success` → `#3A7D5C`. Health status colours were unified.

### Fixed
- Home status pill did nothing on tap; it now opens Device Management.
- History tab spinner could stay forever when loading failed (`AppController.loadHistory`).
- Assistant: retry was never shown; loading older messages jumped to the bottom; the header overflowed at 360 px.
- Trips: the stop button stayed disabled if stopping failed.
- 8 "open details" chevrons pointed backwards in Arabic (`chevron_left` is mirrored in RTL).
- Live charts and sparklines repainted on every controller notification.
- Markdown links were underlined as if tappable; images showed as "!alt"; snake_case words were italicised.
- Destructive actions without confirmation: disconnect, clear BLE log, reset diagnostic session, delete maintenance record from Health.

### Known, not changed
- No English UI yet. There is no localisation layer; it needs an ARB migration.
- The "مؤقت" home page is kept until the user decides.
- Swipe-deleting a notification has no undo.

## [Unreleased] — Firmware 5.2.1: K-Line "BUS INIT" reply fix (2026-12-05)

Found from the first real vehicle log (the user's Golf Mk4, petrol, firmware 5.2.0).

Validation level:
- host tests: library 38 tests / 219 checks, engine 20 tests / 246 checks, 0 failures;
- PlatformIO build succeeded: RAM 53,720 B (16.4 %), Flash 1,524,633 B (48.5 %);
- **not yet flashed or tested on the car.**

### Fixed
- The co-processor answered failed K-Line inits as `BUS INIT: ...ERROR` split over several lines (log excerpt `BUS|INIT:|...ERROR`). 5.2.0 matched only the exact text `BUS INIT`, so it logged `BUS_ERROR`, did not retry, and **never ran the K-Line compatibility pass** (`ATKW0`, `ATST FF`) that exists for VW-style ECUs. Multi-word reply texts are now matched across line breaks (`obdContainsWords` in `utility/obd_detect.h`), in the reply classifier and in the UART link's progress detection.

### Changed
- `FIRMWARE_VERSION` is now `5.2.1`. No BLE command or field changed, and the app needs no update.
- New release images: `firmware_release/telelogger-5.2.1/`. Only `firmware.bin` differs from 5.2.0.
- Expected effect on a car that answers this way: full rounds take longer (each K-Line attempt is retried once, then the compatibility pass runs). A full round with no answering ECU takes about 60 s in simulation.

### Known, not changed
- In the exported log, round `END` entries carry the round's start time, so they sort before that round's `TRY` entries. This is cosmetic.

## [Unreleased] — AI Vehicle Assistant, app side (2026-12-03)

Scope: `AI_VEHICLE_ASSISTANT_REQUIREMENTS.md` — a per-vehicle AI assistant whose answers come from the Backend (Gemini runs on the server only).

Validation level:
- `flutter test` 526 passed (464 existing, unmodified, plus 62 new, all against a **simulated** Backend);
- `flutter analyze` clean.

**The Backend endpoints do not exist yet, so no real Backend integration has been verified.** Every AI feature shows "assistant service not available on the server yet" until the Backend implements `AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md`. Details: `AI_VEHICLE_ASSISTANT_IMPLEMENTATION.md`, `TEST_REPORT.md` Part 3.

### Added
- **Assistant home**, one per registered vehicle:
  - vehicle summary (image, model, health score, current faults, OBD status, live data availability, last scan);
  - dynamic suggested questions (server first, otherwise derived from the vehicle's on-device data, then general fallbacks);
  - new conversation;
  - previous conversations with search, rename, and delete after confirmation.
- **Conversation screen:**
  - multi-turn messages with timestamps;
  - Markdown answers (headings, lists, tables), with correct RTL/LTR for mixed Arabic, English, DTC codes and numbers;
  - answer sections labelled by information kind: vehicle data, confirmed diagnostic, historical, AI interpretation, possible cause, assumption, general knowledge, unavailable;
  - severity, confidence, evidence sufficiency and data age;
  - DTC, sensor and maintenance cards, historical charts, health summary;
  - evidence list that opens the referenced records;
  - allowlisted suggested actions with validation and confirmation;
  - follow-up questions, limitations and recommended tests;
  - copy, share as PDF, regenerate, feedback (helpful, not helpful, incorrect, missing, optional comment);
  - streaming with stages, stop/cancel, retry with the same request id, and every UI state in spec §13.5.
- **Context attachments:**
  - scan sessions, DTCs, freeze frames, current diagnostic report, recorded sensor history, live snapshot (current values, or session min/max/avg), live recordings, maintenance records and plan items, baseline, health score, previous AI analyses, trips, notifications;
  - all shown as removable chips before sending;
  - only IDs, plus compact summaries with sync status for data not yet on the server.
- **"Ask AI Assistant" entry points** in 16 places: dashboard tools, DTC details, faults list, freeze frames, scanner results, health history, session details, live data, sensor details, maintenance centre (screen and per item), baseline, health score, notifications, trip details, reports centre, analysis results.
- **New files:**
  - `lib/models/ai_assistant.dart`, `lib/services/vehicle_assistant_controller.dart`, `lib/services/assistant_context_builder.dart`, `lib/controllers/app_controller_assistant.dart`;
  - `lib/screens/vehicle_assistant_screen.dart`, `lib/screens/assistant_navigation.dart`;
  - `lib/widgets/assistant_components.dart`, `lib/widgets/assistant_markdown.dart`.
- **Tests:** `test/ai_assistant_api_test.dart`, `test/vehicle_assistant_controller_test.dart`, `test/assistant_context_builder_test.dart`, `test/vehicle_assistant_screen_test.dart`.

### Improved / reused (no duplicates)
- **`HealthBackendApi`** extended with the assistant endpoints, reusing its envelope, retries, idempotency and error kinds. Adds:
  - a Server-Sent Events reader with JSON fallback and request abort;
  - HTTPS enforcement and response checks against the requested vehicle/conversation;
  - public `sanitizeUserText()`.
- **Assistant models** are a `part` of `backend_analysis.dart`, so they reuse its tolerant parsers.
- **`VehicleImageCard`** (formerly the private `_VehicleImageCard`) is now public with an optional height. The home screen is unchanged.
- **`AppScope.maybeOf()`** added; `AppController` gained an optional `healthBackendApi` parameter, the `assistant` controller, and `isScanConfirmedOnServer()`.
- **`MaintenanceCenterScreen` and `NotificationsScreen`** gained optional `onAskAssistant` callbacks.
- **Reused:** live snapshots use the existing live data values and send no extra OBD commands; PDF sharing uses the existing report service; navigation reuses `openNotificationLink()`.

### Fixed (found by the new tests before release)
- Phone-width overflows in the user-bubble status row and list titles.
- The answer card needed a `Material` ancestor for list tiles.
- Attachment chips could hide off-screen; they now wrap.

### Backend integration changes
- **New contract `AI_VEHICLE_ASSISTANT_BACKEND_REQUIREMENTS.md`** — endpoints A1–A15 under `/api/health/vehicles/{v}/assistant/…`, all **New**. Covers schemas, SSE events, idempotency, polling, cancellation, context retrieval, token optimisation, Gemini rules, evidence, action allowlist, prompt-injection prevention, rate limits and an acceptance checklist.
- **No existing endpoint was changed.**

## [Unreleased] — Vehicle protocol detection, firmware 5.2.0 (2026-12-02)

Scope: `Improve_Freematics_Firmware.md` (Golf Mk4 2002 cannot connect; multi-protocol detection).

Validation level:
- firmware compiled;
- host simulation tests (library 33/191, engine 20/246);
- `flutter test` 464 passed, `flutter analyze` clean.

**Not flashed. No hardware or vehicle test.** The Golf Mk4 issue is **not** confirmed fixed. See `TEST_REPORT.md` Part 2 and `PROTOCOL_COMPATIBILITY_MATRIX.md`.

### Firmware — details in `FIRMWARE_MODIFICATIONS.md` Part 2

**Fixed**
- K-Line vehicles could practically never be detected:
  - the first answer was awaited for only 1 s, while a 5-baud init needs about 2.3–3.0 s;
  - probes were retried at once;
  - the co-processor was reset (`ATZ`) on every loop cycle.
- Late replies stayed in the UART buffer and were read as the answer to the next command, which shifted every later reply.
- The automatic search never sent `ATSP 0`, so a protocol stored by an earlier `ATSP` could persist.
- CAN 250k numbering: ATDPN `8` was treated as 11-bit (ELM327 meaning). In the Freematics enum, 8 is 29-bit. Affected the UDS gate.
- MEMS sample counter could wrap during long OBD waits.

**Added**
- Detection engine:
  - cached protocol → automatic search → CAN 11/500, 29/500, 11/250, 29/250 → KWP2000 fast → KWP2000 5-baud → ISO 9141-2 → K-Line compatibility pass;
  - per-protocol timing, validated `0100` replies, bounded rounds with back-off, an immediate round on engine start, and session recovery.
- Persistence of the working protocol and of the manual selection (NVS).
- BLE commands `DET?`, `PROTOS?`, `DETLOG?`, `DETECT`, `DETECT FULL`, `OBDRESET`, `PROTO=`, `PROTOCLR`, `PHINT=`.
- New fields in `STAT?` (`DET`, `PROTO`), `PROTO?` (`SEL`, `CACHED`, `BUS`, `BITS`) and `CAP?` (`CMDS`).
- Detection log (24 entries): time, protocol, pass, request, result, probes, response time, duration, adapter command support, reply excerpt; per round: result, attempts, duration, voltage.
- BLE is answered during detection (link idle callback).
- VAG KW1281 as an experimental manual option, never automatic.
- Library: `COBD::init` options and result report, `COBD::detectProtocol`, `COBD::getProtocol`, `CLink::flushInput`, `utility/obd_detect.h`.
- Version `telelogger 5.2.0` (BLE protocol stays 2).

**Unchanged:**
- all 5.1.0 commands and their formats;
- `COBD::init()` without options (other sketches);
- `config.h`, `platformio.ini`.

Nothing was deleted.

### App
- Connection phases (`lib/models/protocol_detection.dart`). They separate Bluetooth, interface, detecting, protocol detected, ECU connected, unsupported protocol, no ECU response, init failed, and interrupted. **Bluetooth alone is never shown as a vehicle connection.**
- New "الاتصال بالمركبة وكشف البروتوكول" (vehicle connection and protocol detection) card in Device management. It shows:
  - detection progress (step, protocol, init method, time);
  - the detected protocol (bus, CAN bits, PIDs);
  - the failure reason with advice;
  - status rows (selection, stored protocol, last round, failed rounds, next retry, voltage);
  - the manual selector (only protocols the device supports, with a warning for experimental ones);
  - buttons for retry, full detection, reset session and clear stored protocol;
  - the supported-protocol list;
  - log export (copy or PDF).
- `BleObdService`: detection status, catalog and log; polling every 2 s while detection runs or is shown; whitelist for the new commands. `OBDRESET` is no longer counted as an OBD reply.
- `AppController`: connection tools, per-vehicle protocol memory and hint (`PHINT=`), and a sanitized export (no VIN, location or network settings; masked device id).
- The vehicle overview and the diagnostic scanner show the connection phase.
- `diagnostic_scan_service`: CAN 11/29-bit is derived from `BUS`/`BITS`/`DP` text (fixes 29-bit 250k vehicles being treated as 11-bit).
- Tests: `protocol_detection_test` (20), `vehicle_connection_tools_test` (9), `vehicle_connection_card_test` (4).

### Tooling and release files
- `firmware_tests/`: host test harness (real library code plus a simulated co-processor and vehicle).
- `firmware_release/telelogger-5.2.0/` and `firmware_release/telelogger-5.1.0-rollback/`: flash images with SHA-256 sums.

### Documentation
- New: `PROTOCOL_COMPATIBILITY_MATRIX.md`, `PROTOCOL_DETECTION_ANALYSIS.md`, `IMPLEMENTATION_PROGRESS.md`.
- Updated: `FIRMWARE_MODIFICATIONS.md` (Part 2: changes, before/after code, build, install, backup, rollback), `BLUETOOTH_PROTOCOL_SPECIFICATION.md` (§4, §5, §6, §8.2–§8.7, §9, §10), `TEST_REPORT.md` (Part 2), `DEVICE_CAPABILITIES.md` (§2).

### Compatibility
| App | Firmware | Result |
|---|---|---|
| New app | 5.2.0 | Full feature set |
| New app | 5.1.0 | Works; detection tools hidden behind an "update firmware" notice |
| Old app | 5.2.0 | Works; new fields ignored |

## [Unreleased] — Intelligent Vehicle Diagnostics & Health Management (2026-12-01)

Validation level: software tests (unit, widget, simulated device) and a firmware compile. **No physical hardware, vehicle or deployed-backend testing.** See `TEST_REPORT.md`.

### Firmware (`Freematics-master/firmware_v5/telelogger`, `libraries/FreematicsPlus`) — details in `FIRMWARE_MODIFICATIONS.md`

**Fixed**
- The firmware did not compile: `utility/OBD.h` was missing a comma before `PROTO_VAG_KW1281`.
- The `01xx` command returned a fabricated `0` for PIDs that had never been read.
- `01xx` could start a nested OBD transaction from `idleTasks()`. Commands that need the OBD link are now deferred.
- BLE replies longer than MTU−3 were silently truncated. They are now sent as chunked notifications.
- Commands queued before a disconnect survived it. The queue is now drained and the MTU reset on disconnect.
- `CLink_UART::receive` had an `unsigned char` counter that overflowed, and missed a `\r>` prompt split across two reads.

**Added**
- Firmware identity `telelogger 5.1.0` and BLE protocol v2.
- New commands `VER?`, `CAP?`, `STAT?` and `PROTO?`.
- `#tag:` request/response matching.
- Read-only passthrough `OBD`/`OBDH` for modes 01/02/03/05/06/07/09/0A. Modes 04 and 08 are refused.
- Experimental read-only `UDS`: 0x19 01/02 and 0x22, addresses 7E0–7E7 only, 11-bit CAN.

**Changed**
- `DTCCLR` is refused with `ERR:MOVING` while the vehicle is moving.
- The legacy `02` command is unchanged for backward compatibility but documented as not being freeze-frame data.

### App — transport and protocol
- `BleObdService`: priority command queue with request caps, `\r` framing, and tag matching on v2 firmware. Incomplete replies are no longer treated as success.
- `BleObdService`: auto-reconnect with backoff, Bluetooth adapter on/off handling, and last-device memory. Firmware version and capability detection, `STAT?` keep-alive, and a vehicle-link state that is separate from the Bluetooth state. Link statistics.
- Structured error classification (`ObdErrorKind`) with user-facing Arabic messages (`ObdResponseClassifier`).
- **PID catalog** (`obd_pid_catalog.dart`) is now the single source for ~55 Mode 01 PIDs (label, unit, decoder, physical range, polling tier). `ObdParser` delegates to it, and a missing data byte is no longer decoded as `0`.
- **Readiness decoding fixed** to SAE J1979: B low bits mean supported, B high bits mean incomplete, C means available, D means incomplete; EVAP is bit 2; diesel uses its own table. "Not reported" is now distinguished from "no monitors".
- `obd_frames.dart`: headered multi-ECU parsing (CAN 11/29-bit with ISO-TP reassembly, K-Line), per-mode DTC decoding, UDS status decoding and Mode 06 results.

### App — diagnostics and history
- `DiagnosticScanService`: comprehensive read-only scan. It covers:
  - device and vehicle link, protocol
  - ECU discovery, supported PIDs, MIL and readiness
  - stored, pending and permanent DTCs per ECU
  - real freeze frames, VIN with fallback, ECU names
  - odometer (PID A6) and distance and time since clear
  - Mode 06, optional UDS, batched live snapshot, device voltage
  - conservative per-system classification: unsupported systems are never shown as healthy
- A limited legacy path for v1 firmware.
- Freeze frame: the real Mode 02 read on v2 firmware. The v1 behaviour, which overwrote the DTC list with a copy of Mode 03 codes, was removed (data-integrity fix).
- `DiagnosticScanSession` gains:
  - `pendingCodes` and `permanentCodes`
  - `firmwareVersion`
  - `odometerKm` and `odometerSource`
  - `userNotes`
  - `details`, the full scan result
- `DtcRecord` gains lifecycle fields:
  - odometer at first and last detection
  - `reappearanceCount`
  - `manuallyClearedAt` and `returnedAfterClear`
  - `statesSeen`
- New repository method `recordManualClear`, also implemented as the remote `POST /dtcs/clear-events`.
- DTC clear: app-side moving guard, a clearer confirmation dialog, and history kept.
- New-fault, recurring-fault and critical-fault notifications after each scan and analysis.

### App — new modules
- **Live data:** dynamic supported-PID polling with tiers, batched on CAN, every 2 s. Min, max and average, stale detection, favorites, and recording with local storage.
- **Maintenance Center:** plan items with km and time intervals, due, upcoming and overdue states, an estimated date based on actual average daily distance, and an odometer with explicit source. "Serviced" writes into the existing maintenance history.
- **Notifications center:** local rules (generic, labelled safety guards with consecutive-sample confirmation), deduplication, cooldowns, rate limits and preferences. Local versus backend detection is shown, and notifications deep-link to their source.
- **Trip logging:** speed integration with gap handling, idle and run time, coolant, fuel (or a clearly labelled MAF estimate), and completeness rules. Crash-safe recovery.
- **Vehicle Health Baseline:**
  - operating-condition classification
  - Welford aggregates per sensor and condition
  - fault-context exclusion and plausibility filtering
  - completeness tracking and a submit/abort window
  - a clearly labelled local preliminary comparison
  - a backend comparison model
- **Operating condition classifier**, shared by trips and the baseline.
- **Persistence:** the selected vehicle is restored at startup, and each device is associated with its vehicle.
- **PDF reports:** typed reports (quick, comprehensive, DTC, AI, multi-session, health, maintenance, baseline, pre/post repair) with options to include or exclude sections and to mask the VIN or hide the vehicle name. Adds a report ID, device and firmware, odometer source, a summary with coverage, per-ECU DTC states, a systems table that marks untested systems, and freeze-frame values.
- **Dashboard:** vehicle overview (Bluetooth status versus vehicle link, faults, local health, maintenance, notifications, last scan, baseline), a tools hub, and a notifications bell.
- **New screens:**
  - Diagnostic Scanner (progress, results grouped by system, freeze frames, Mode 06, ECUs, step log, save, PDF, guarded clear)
  - Vehicle Systems; Device Management (firmware, capabilities, vehicle link, link statistics, communication log)
  - Live Data (gauges, charts, categories, favorites, stale and unsupported markers, recordings)
  - Maintenance Center; Notifications; Trips; Baseline
  - AI Multi-Session Analysis (filters, DTC search, selection, payload preview, submission, polling and resume, results with possible versus confirmed causes, history)
  - Reports Center (9 report types, options, `PdfPreview` print and share); Sync status (outbox)
- **Health tab:** server health-score card, kept separate from the local estimate.
- **Backend integration:** `HealthBackendApi` (retries, idempotency, in-flight dedupe, typed errors), a persistent outbox (trips, odometer, maintenance plan, capabilities, live recordings, scans whose save failed), baseline submit and fetch, backend notifications pull, server health score, multi-session analysis with bounded polling and a local cache.
- `AppController` no longer throws when an async task finishes after dispose.

### Documentation
- `PROJECT_ANALYSIS.md`, `IMPLEMENTATION_PLAN.md`, `DEVICE_CAPABILITIES.md`, `FIRMWARE_MODIFICATIONS.md`, `BLUETOOTH_PROTOCOL_SPECIFICATION.md`, `BACKEND_API_REQUIREMENTS.md`, `TEST_REPORT.md`, `FEATURE_RECOMMENDATIONS.md`.

### Compatibility
- No breaking changes. The new app works with v1 firmware (legacy mode). Old apps work with the v2 firmware.
- Locally stored JSON stays readable: all new model fields are optional.
- One test fixture was corrected: `test/mil_status_test.dart` encoded the previous, incorrect readiness semantics.
