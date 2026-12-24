# Animation Guidelines

Principle: **motion explains state; it never decorates, delays or invents data.**

Diagnostic and Bluetooth work always takes priority over visual effects. If an animation could make a value look different from what the vehicle reported, or make an operation look further along than it is, it is not allowed.

---

## 1. Architecture

| Layer | File | Role |
|---|---|---|
| Tokens | `lib/widgets/app_motion.dart` → `AppMotion` | Every duration and curve in the app |
| Policy | `lib/main.dart` → `AppPolicies` | One switch for "reduce motion", applied through `MediaQueryData.disableAnimations`, so Flutter's own widgets and every `AppMotion` component respect it automatically |
| Haptics | `MotionSettings` + `AppHaptics` (`app_motion.dart`) | Optional vibration, off when the user disables it |
| Components | `app_motion.dart` | Reusable animated widgets (§3) |
| Page transitions | `AppPageTransitions` (in `PageTransitionsTheme`) | Directional slide + fade on Android/Windows/Linux; native Cupertino on iOS/macOS |

**Libraries:** none were added. Everything uses Flutter's built-in implicit animations (`TweenAnimationBuilder`, `AnimatedSwitcher`, `AnimatedSize`, `AnimatedContainer`, `AnimatedRotation`), `AnimationController` where a loop is needed, and `CustomPainter`.

### When is motion reduced?
`AppPolicies` sets `disableAnimations = true` when **any** of these is true:
1. The OS accessibility setting is on (Android "Remove animations", iOS "Reduce Motion").
2. The in-app option *Settings → الحركة وسهولة الاستخدام → تقليل الحركة* is on (`AppController.reduceMotion`, persisted).
3. **The vehicle is moving:** `AppController.vehicleInMotion` is true when the last *fresh* (non-stale) speed reading is at least 5 km/h. If speed is unknown or stale, the vehicle is not assumed to be moving.

When reduced, components show their final state immediately. Busy indicators that carry meaning stay visible (a static icon plus a small spinner) because "something is in progress" is information, not decoration.

The theme cross-fade on light/dark switch also respects the in-app option (`themeAnimationDuration`).

---

## 2. Durations and curves (`AppMotion`)

| Token | ms | Use |
|---|---|---|
| `instant` | 90 | Press feedback |
| `quick` | 150 | Scale on press, small text swaps |
| `short` | 200 | Chip/pill/tag colour and label changes |
| `card` | 260 | Expand/collapse, tab content, star toggle |
| `page` | 300 | Route transitions, tab switch, auto-scroll to a new message |
| `emphasis` | 420 | Sheets/dialogs (with `sheetStyle`), success check, empty-state icon |
| `value` | 320 | **Live value transitions.** Must stay far below the poll interval (2 s on firmware v2) |
| `progress` | 700 | Progress bars, maintenance and baseline bars |
| `ambient` | 1600 | One cycle of an indeterminate loop (pulse, radar ripple) |
| score | 900 | Health score ring count-up (`ScoreRing`, remote score) |

| Curve | Use |
|---|---|
| `standard` = easeOutCubic | Entrances, value changes |
| `emphasized` = easeInOutCubicEmphasized | Sheets, expand/collapse, ring fill |
| `exit` = easeInCubic | Outgoing content |
| `spring` = easeOutBack | Success check, favourite star, empty-state icon (small overshoot only) |
| `move` = easeInOutCubic | On-screen movement from one place to another: the home welcome card collapsing into the connection badge while the vehicle card rises. Symmetric, so a short (~350 ms) move reads as motion and not as a jump. `emphasized` front-loads ~80 % of the travel. |

**Home connection transition** (`lib/screens/home_widgets/home_connection.dart`, driven by `HomeScreen`):
- One `AnimationController` (350 ms, `move`) drives everything: the welcome card's slot height collapses (so the vehicle card rises with its image size and crop unchanged), the card's visual layer flies from its own rect into the header badge's measured rect in the root `Overlay` (works in RTL and LTR at any size), the content fades, and the badge gets a small receive pulse at the end.
- Triggered only by the real `ObdConnectionStatus.connected` transition. Repeated notifications are ignored because the target did not change. `animateTo` retargets from the current value, so a drop mid-flight reverses smoothly.
- Losing the connection brings the card back with a reverse entrance; vehicle data stays visible.
- When Home is not on screen (another tab, a sheet or a pushed screen on top), there is no flight: the final state is applied directly, so nothing is drawn over another screen.
- Reduced motion: a 160 ms fade, then the slot collapses at once. No movement or scaling.

**Home vehicle overview carousel** (`lib/screens/home_widgets/vehicle_overview_carousel.dart`):
- `PageView` with snapping. No auto-rotation.
- Neighboring pages scale to 94 % and fade to 60 % (`easeOut` on distance), so cards separate mid-swipe and sit flush at rest.
- The carousel height is interpolated between the measured heights of the two pages while swiping. When a settled page's content changes, the height animates over `card` (260 ms).
- The indicator pill width and color follow the page position continuously. A tap animates over `page` (300 ms, `move`).
- Gauges reuse `LiveGauge`'s value tween (`value`). New favorite tiles use `MotionEntrance`. Maintenance counts use `AnimatedNumber`, progress uses `AnimatedProgressBar`, and buttons use `MotionPress`.
- Reduced motion: no scale or fade; indicator taps jump.

**Quick AI bar, AI tab and hero image** (`quick_ai_bar.dart`, `main_shell.dart`, `vehicle_card.dart`):
- `QuickAIConversationBar` press: `MotionPress` 0.98 (button 0.9).
- Bar → conversation: `_QuickAIRoute` fades, rises 6 % and scales 0.97 → 1 from the bottom over `page` (300 ms, `standard`), and reverses over `short` with `exit`. The composer gets focus after the route animation completes, so the keyboard doesn't overlap the motion.
- Bottom navigation: the selected icon pops 0.82 → 1 (`spring`, `card`) alongside the existing indicator animation.
- `HeaderHistoryButton`: `MotionPress` 0.9.
- `VehicleHeroImageContainer`: height changes tween over `card` (`standard`).
- Reduced motion: instant route, no icon pop, immediate size changes.

**Tools** (`home_quick_tools.dart`, `all_tools_screen.dart`):
- `QuickToolCard` press: `MotionPress` 0.96; `ViewAllToolsButton` press 0.97.
- "View More" and the Tools tab use the existing tab transition (2.5 % slide plus fade, `page`). The grid enters with `MotionEntrance`. The accent navigation indicator and selected-icon pop use `card`.
- Reduced motion: immediate tab switch, no entrance or pop.

`AppMotion.duration(context, d)` returns `Duration.zero` under reduced motion. `AppMotion.sheetStyle(context)` returns `AnimationStyle.noAnimation` under reduced motion.

---

## 3. Reusable components

| Component | What it animates | Guarantees |
|---|---|---|
| `MotionPress` | Scale to 0.97 while pressed | Does not intercept taps or semantics |
| `MotionEntrance` | Fade + 8 px rise once on mount, staggered by `index` (capped at 4) | Never replays on rebuild |
| `MotionSwitcher` | Fade + slight rise between keyed states (loading → content, label changes) | Zero duration when reduced |
| `MotionSkeleton` / `SkeletonList` | Shimmer that sweeps in reading direction (right to left in Arabic) | Stops when reduced **or** when its tab is hidden (`TickerMode`); has a `RepaintBoundary`; `SkeletonList` announces a label |
| `AnimatedNumber` | Count from the previous real value to the new one | The screen reader always hears the **final** value; `null` shows "—" with no motion; the final frame uses the original formatting |
| `AnimatedProgressBar` | Fill from the previous real fraction | `null` + `busy` = indeterminate; `null` alone = empty track (not 0 %); semantics value "NN%" |
| `ScoreRing` | Ring fill + count-up | `null` shows "—" and an empty ring; semantics "… : 72 من 100" |
| `PulseDot` | Pulse ring around a status dot | Runs **only** while `active` (connecting/scanning) and the screen is visible |
| `ScanPulse` | Radar ripples around an icon | Indeterminate; used only while a real operation runs (BLE discovery, comprehensive scan, PDF generation). Reduced: icon + small spinner |
| `SuccessCheck` | Check badge with a small spring | Static when reduced |
| `MotionExpandable` | Height (`AnimatedSize`) + chevron rotation | Semantics `expanded`; haptic on toggle |
| `AppPageTransitions` | Incoming page slides from the reading direction; outgoing page shifts slightly | Direction flips for RTL/LTR; skipped when reduced |

---

## 4. Screen transition standards

- **Routes:** `AppPageTransitions` on Android, Windows and Linux (a 4 % slide in from the start edge plus a fade, while the previous page slides 2 % the other way); native Cupertino on iOS and macOS.
- **Tabs (`MainShell`):** content fades and slides 2.5 % in the direction of travel. The `IndexedStack` keeps state; hidden tabs have `TickerMode` off, so their animations pause. Tapping the active tab scrolls it to the top (animated, or a jump when reduced).
- **Navigation rail and bar:** the indicator animates over `AppMotion.card`.
- **Bottom sheets:** `sheetAnimationStyle: AppMotion.sheetStyle(context)` (340 ms in, 220 ms out).
- **Dialogs:** `confirmAction` uses the same style.
- **Expandable sections:** `MotionExpandable`, and `ExpansionTile` through `expansionTileTheme.expansionAnimationStyle`.
- **`AnimatedSize`:** always pass `AppMotion.sizeDuration(context, …)`, not `AppMotion.duration`. A zero duration raises a layout error when motion is reduced.
- **Vehicle switching:** the vehicle sheet uses the sheet style. Dashboard content that depends on the vehicle cross-fades through `MotionSwitcher` in the hero status line and overview values. Cached data from another vehicle is never animated in. All values come from the controller for the current vehicle.

---

## 5. Micro-interaction standards

| Element | Feedback |
|---|---|
| Buttons, cards, tiles | Ink ripple (theme) + `MotionPress` scale on cards and tiles |
| Navigation items | Indicator animation + selection haptic |
| Switches | Thumb icon (✓) + track colour, so the state is not shown by colour alone |
| Checkboxes (session selection) | Selection haptic + semantic label |
| Favourite sensor star | Spring scale swap of the icon + haptic; 44 px target |
| Expandable sections | Chevron rotation + size animation |
| Success | `showFeedback(tone: healthy)` snackbar with icon + light haptic; `showResultSheet` shows `SuccessCheck` |
| Errors | `ErrorBanner` / feedback with the critical tone + medium haptic; banners are live regions |
| Copy actions (DTC badge) | Snackbar + selection haptic |

Haptics are never the only feedback; each one accompanies a visible change.

---

## 6. Diagnostic animations (honest progress)

| Operation | Animation | Source of truth |
|---|---|---|
| Bluetooth discovery | `ScanPulse` (bluetooth icon), only while `status == scanning` and no device has been found yet | `ObdConnectionStatus.scanning` |
| Bluetooth connecting / reconnecting | `StatusPill` with `PulseDot` | Connection status stream |
| Protocol detection | Connection-card steps (Bluetooth → interface → protocol → ECU). The current step shows a "sync" icon; completed steps a check; failure a warning icon. Bars animate colour only when the **reported** phase changes | `VehicleConnectionPhase` from firmware |
| Comprehensive scan | `ScanPulse` (indeterminate) + label of the system being scanned (animated swap) + progress bar of **completed** steps `(step − 1) / total`. The bar is indeterminate until the first progress report | `scanProgress` from `DiagnosticScanService` |
| Scan completion | Feedback snackbar with the tone of the real result: complete = healthy, partial/cancelled = warning, failed = critical | `ComprehensiveScanResult.completeness` |
| Fault detection | Fault tiles enter with `MotionEntrance`, keyed by code | Real DTC list |
| Connection recovery | Pill pulses while `reconnecting`; no "connected" state is shown before the status stream confirms it | Status stream |

The service increments its step counter when a step **starts**, so the bar uses `step − 1`. The bar therefore never reads 100 % while the last step is still running. Cancel takes effect after the current step, and the button says "جارٍ الإلغاء بعد الخطوة الحالية...".

Leaving the scanner during a scan asks for confirmation and explains that the scan **continues in the background**. Navigation never cancels or interrupts diagnostics silently.

---

## 7. Live data animations

- **Number:** shows the real value **immediately** (no tween on the text), so it is never delayed or shown as an in-between value.
- **Gauge arc:** glides to the new value over `AppMotion.value` (320 ms). The poll interval is 2 s or more, so the arc settles long before the next reading; when a new reading arrives mid-tween, the tween retargets from where it is.
- **Stale reading:** the arc turns muted and the badge says "قديمة". **Out of physical range:** red with a text badge. These are state changes, not animations.
- **Charts:** no animation on update (avoids extra work at high update rates). The touch tooltip appears instantly. Painters repaint only when data really changes: `LiveValue.history` now returns a stable list per reading, and `shouldRepaint` compares every visual input.
- **Favourite star:** spring swap.
- **Reduced motion or driving:** the arc jumps directly to the value.

---

## 8. Health, maintenance and baseline animations

- Health score (`ScoreRing`, remote score `AnimatedNumber`): count and fill from the previous real score to the new one, and settle on the exact value. `null` = "—".
- Health bars, system bars, maintenance interval bars, baseline completeness: `AnimatedProgressBar`. Overdue items fill to 100 % in the danger colour, with the overrun stated in text.
- Maintenance summary counts: `AnimatedNumber`.
- Baseline deviation marker: slides from the reference (centre) to the reported deviation.

---

## 9. AI assistant animations

- New messages (only the latest two, so scrolling history does not replay them) enter with `MotionEntrance`.
- **Waiting indicator:** shown **only** while the request is really pending, or streaming with no text yet (the status comes from the controller). There is no artificial typing animation.
- **Streaming:** the server streams over SSE; the text grows as deltas arrive, and auto-scroll follows by jumping (no pile-up of animations).
- **Auto-scroll:** a new message at the bottom animates to the end (`AppMotion.page`, or a jump when reduced). It happens only when the user is near the bottom or a new message arrived. **Loading older messages never jumps to the bottom** (fixed by comparing the last message id).
- A completed answer is a live region for screen readers.
- Service-unavailable and errors use a calm notice with a working retry.

---

## 10. Loading animations

| Situation | Pattern |
|---|---|
| Screen content loading (faults, health, history, maintenance, AI sessions, sync queue, health record sections, fault details) | `SkeletonList` / `MotionSkeleton` shaped like the content, with a text label |
| Short action inside a button | 18 px spinner in the button + changed label |
| Background refresh of visible content | 2 px linear bar at the top; content stays visible |
| Pull to refresh | Platform `RefreshIndicator` (dashboard, faults, history, maintenance, server history, baseline, health) |
| Operation without measurable progress | `ScanPulse` or an indeterminate bar, never a fake percentage |

No delays are added to show an animation: skeletons are replaced the moment data arrives.

---

## 11. Performance rules

1. Use implicit animations by default; an explicit `AnimationController` only for loops. Every controller is disposed in `dispose()`.
2. Loops (`PulseDot`, `ScanPulse`, `MotionSkeleton`) check `TickerMode` and reduced motion in `didChangeDependencies`. They stop when their tab is hidden, when they are inactive, or when motion is reduced. This is verified by tests through `transientCallbackCount`.
3. Painted widgets sit inside a `RepaintBoundary` (gauge arc, ring, ripples, skeleton, charts). `shouldRepaint` compares every input.
4. Do not animate frequently-updating text. Live numbers swap instantly; only the gauge arc tweens.
5. No animation is attached to `AppController.notifyListeners` itself. Animations are local to the widgets whose values changed.
6. Lists animate entrance once (`MotionEntrance`). Long lists animate only the first items (notifications: 8; assistant: the latest 2).
7. Motion is reduced automatically while driving, which also lowers GPU/CPU use when the phone is in a car mount.

**Measured here:** widget tests confirm that loops stop when hidden or reduced, and that values settle exactly. **Not measured here:** frame rate, CPU, memory and battery need a physical device with Flutter DevTools (`flutter run --profile`). See `TEST_REPORT.md` Part 4.
