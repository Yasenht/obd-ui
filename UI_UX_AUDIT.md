# UI/UX Audit — DriveScope (Flutter app)

**Date:** 2026-12-05
**Scope:** `UI_UX_REDESIGN_AND_ANIMATION_REQUIREMENTS.md` §3: a full audit of the existing app before the redesign.
**Method:** every screen and shared widget under `lib/screens/`, `lib/screens/home_widgets/` and `lib/widgets/` was read in full. Style values were counted with scripts. Each widget test that pumps a screen was reviewed for the finders it depends on.
**Baseline:** `flutter analyze` → no issues. `flutter test` → 526 passed, 0 failed.

The fixes for these findings are listed in `UI_UX_IMPROVEMENTS.md`. The tokens and standards are in `DESIGN_SYSTEM.md` and `ANIMATION_GUIDELINES.md`.

---

## 1. Inventory

| Area | Screens / widgets | Size |
|---|---|---|
| Shell & navigation | `main.dart` (splash, `MaterialApp`), `main_shell.dart` (5-tab `NavigationBar` + `IndexedStack`) | 290 lines |
| Home | `home_screen.dart` (dashboard + a "temporary" diagnostic page), `home_widgets/home_sections.dart`, `home_widgets/vehicle_overview.dart` (overview card, ToolsHub with 12 tools, notification bell) | 3,000 lines |
| Faults | `faults_screen.dart`, `fault_details_screen.dart` | 1,780 lines |
| Diagnostics | `diagnostic_scanner_screen.dart`, `vehicle_systems_screen.dart`, `diagnostic_common.dart` | 2,900 lines |
| Live data | `live_data_screen.dart`, `widgets/live_gauge.dart`, `widgets/health_chart.dart` | 2,830 lines |
| Health | `health_screen.dart`, `widgets/remote_health_score_card.dart`, `baseline_screen.dart`, `maintenance_center_screen.dart` | 5,780 lines |
| History | `history_screen.dart` (local tab), `vehicle_diagnostic_history_screen.dart` (server), `vehicle_health_record_screen.dart`, `trips_screen.dart` | 2,550 lines |
| AI | `ai_analysis_screen.dart`, `vehicle_assistant_screen.dart`, `assistant_navigation.dart`, `widgets/assistant_components.dart`, `widgets/assistant_markdown.dart` | 6,450 lines |
| Reports | `reports_center_screen.dart`, `report_preview.dart` | 975 lines |
| Device | `device_management_screen.dart`, `vehicle_connection_card.dart`, `widgets/vehicle_picker.dart` | 2,270 lines |
| Other | `settings_screen.dart`, `notifications_screen.dart`, `sync_status_screen.dart` | 1,660 lines |

No authentication, onboarding or user-profile screens exist in the app. The spec's §6 "Additional Screens" items for those are **not applicable**. Nothing was invented to fill them.

---

## 2. Design system: what existed

| Piece | State before | Problem |
|---|---|---|
| Colours | `AppColors` + `Palette.of(context)` (light/dark). Screens contain no raw `Color(0x…)` literals. | Semantic colours (`success`, `warning`, `error`) had a **single value for both themes**. Measured contrast of `error #C75555` on the dark card `#27374D` was **2.8:1**, and on white 4.3:1. Both fail WCAG AA for the 10–12 px text they are used on. There was no `info` or `maintenance` colour. Status colour maps were re-implemented per screen and disagreed: health "attention" and "warning" shared one colour, so did "medium" and "high" (`health_screen` 1915 vs `remote_health_score_card` 166). |
| Typography | `Typography.material2021`, Inter + Tajawal fallback | **~600 hard-coded `fontSize:` literals** across screens, in 22 distinct values. **~220 were below 12 px** (7.5, 8.5, 9, 9.5, 10, 10.5, 11). The type scale had no tokens. |
| Spacing | `kScreenPadding` only | Most paddings are literal values, mostly multiples of 2 rather than 4. |
| Radius | `kRadius` 16, `kRadiusSmall` 12 | 15 distinct literal radii (3, 4, 6, 8, 10, 11, 12, 13, 14, 16, 20, 26, 30 …). |
| Elevation | `CardTheme` elevation 1 | No shadow tokens. |
| Motion | `AppMotion` (3 durations), `MotionPress`, `MotionEntrance`, `MotionSkeleton`, `AppPageTransitions` | Good primitives, but used on only about a third of the screens. There was no animated number, progress bar, score ring, expandable section, pulse or scan indicator, so screens jumped between values. |
| Shared components | `SectionHeader`, `StatusPill`, `ErrorBanner`, `EmptyState`, `MetricTile`, `DtcCodeBadge`, `showResultSheet`, `DiagCard`, `DiagInfoRow`, `DiagTag`, `DiagNotice` | These are well designed but **re-implemented locally** many times. Examples: `_Card`, `_Chip`, `_Notice` (baseline); `_CardShell`, `_Pill`, `_WarningBanner`, `_InfoLine` (maintenance); `_Badge`, `_NoteCard`, `_MiniStat`, `_DetailRow` (live data); `_MenuChip`, `_ItemBox` (AI analysis); `_NoticeBanner`, `_HintLine` (trips); `_Chip`, `_DetectionNote` (notifications). In addition, at least 12 hand-built "38 px icon + title + subtitle" card headers duplicate `DiagCard`. |

---

## 3. Findings by category

Severity: **H** (blocks or misleads the user, or is an accessibility failure), **M** (friction or inconsistency), **L** (polish).

### 3.1 Navigation

| # | Finding | Sev |
|---|---|---|
| N1 | Android back on a non-Home tab exits the app instead of returning to Home. The `MainShell` has no `PopScope`. | H |
| N2 | `NavigationBar` has a fixed `height: 66`, so labels clip at large text sizes. The Faults badge has no semantic label ("3 faults"). The Faults `selectedIcon` is not coloured like the others. | M |
| N3 | Tablets and landscape: the bottom bar stretches across the full width and content lines become very long. There is no rail and no max content width. | M |
| N4 | Re-tapping the active tab does nothing. The platform convention is scroll-to-top. | L |
| N5 | Home status pill (`_HomeStatusIndicator`): a ~22 px `GestureDetector` with no semantics. Its `scrollInto` target is built with `useScrollKey:false`, so **the tap does nothing on the dashboard**. | H |
| N6 | The dashboard shows a "مؤقت" (temporary) AppBar action that opens a second home page duplicating the connection, vehicle and quick-scan sections. It is a confusing parallel entry point. It is **kept** (removing it needs the user's approval) but made secondary. | M |
| N7 | `ToolsHub` lists 12 equal tiles in enum order, so frequent tools are not prioritised. | M |
| N8 | Leaving the diagnostic scanner during a scan neither warns nor explains that the scan continues in the background. | M |
| N9 | `HomeSections.scrollInto` always animates for 450 ms and ignores reduced motion. | L |

### 3.2 Loading, empty, error and offline states

| # | Finding | Sev |
|---|---|---|
| S1 | **Raw technical errors shown as the primary message** in many places. Examples: `controller.error`, `dtcAnalysisError` (`'…: $error'`), `fault.error`, `'$e'` in snackbars, `lastError` on the sync and link cards, `remoteError` on the baseline, `'تعذر توليد التقرير: $error'` in the PDF preview, HTTP codes and a requirements file name in the assistant "unavailable" hint. | H |
| S2 | Full-screen `CircularProgressIndicator` while loading in Faults, History, Trips, Health, Baseline, Maintenance, the health record and the report preview. Layout jumps when content arrives. | M |
| S3 | `HistoryScreen`: `loadHistory` has no error path in the UI, so the spinner can stay forever on a failure. | M |
| S4 | No Bluetooth-off or permission-required state with an action. Adapter off or unauthorized appears only as warning-coloured text on the device card. | H |
| S5 | Assistant `_IssueView` accepts `onRetry` but never renders it, so the retry passed to it does nothing. Send stays enabled when the service is unavailable. | H |
| S6 | Health screen: "never loaded" and "load failed" share one empty state with no retry. Pull-to-refresh exists only once data is loaded. | M |
| S7 | Several empty states are plain `Text` instead of `EmptyState` (device lists, health timelines, server history). | L |

### 3.3 Information hierarchy and progressive disclosure

| # | Finding | Sev |
|---|---|---|
| I1 | **Fault details** opens with raw camelCase API keys (`possibleCauses:` …) at 10–11 px. It does not show the ECU, DTC state or freeze frame that the controller already has. There is no simple explanation first. | H |
| I2 | **Fault list tiles** dump `field: value` lines (`totalFaults: … status: …`). There is no plain-language line and no severity chip. | H |
| I3 | The diagnostic scanner result shows 15+ cards at the same visual weight. Mode 06, ECUs, distances and the raw step log sit next to the verdict. | M |
| I4 | The health screen stacks five full-width action buttons (PDF, save locally, save to server …) above the findings. | M |
| I5 | Reports Center: nine report tiles in enum order with no categories. Each card is not tappable as a whole. | M |
| I6 | Settings: the developer tools (manual terminal, BLE log) have the same weight as the appearance options. There are no motion or haptics options. | M |

### 3.4 Data visualisation

| # | Finding | Sev |
|---|---|---|
| D1 | Gauges, health score, maintenance, baseline and completeness bars **jump** between values, with no tween. | M |
| D2 | `LiveValue.history` returned a new unmodifiable list on every call. Painters compare by identity, so **line charts and sparklines repaint on every rebuild**. | M |
| D3 | `LiveGaugePainter.shouldRepaint` ignores `markerColor`/`strokeWidth`, and `LiveLineChartPainter.shouldRepaint` ignores `labelColor`/`format`, so theme switches can leave stale paint. | L |
| D4 | Charts have no semantics, and the sparkline average line has no label. | M |
| D5 | Baseline deviations are text only, with no visual "position vs reference" indicator. A null completeness is drawn the same as 0 %. | M |
| D6 | The live gauge range is the PID encoding range (RPM 0–16383), so normal values barely move the needle. This is **noted, not changed**: choosing "typical" ranges would be an arbitrary healthy range, which the spec forbids. | L |

### 3.5 Interaction feedback and safety

| # | Finding | Sev |
|---|---|---|
| F1 | Destructive actions without confirmation: disconnect (home, device management), clear BLE log (settings, device management), clear vehicle selection, reset diagnostic session (connection card), delete a maintenance item from the health screen, swipe-delete a notification (no undo). | H |
| F2 | Two different clear-DTC flows: the scanner uses a 2-step flow with a checkbox, while the Faults tab uses a single dialog. Both stay blocked while moving and disconnected (`clearFaultCodes` in the controller enforces the speed check). | M |
| F3 | No haptic feedback anywhere. | L |
| F4 | Success feedback is inconsistent: some actions use a snackbar, some use a sheet, some show nothing (assistant rename/delete, report save). | L |

### 3.6 Accessibility

| # | Finding | Sev |
|---|---|---|
| A1 | About 220 text styles below 12 px. Gauge edge labels are 9 px. | H |
| A2 | Semantic colours fail contrast in dark mode (see §2). | H |
| A3 | `IconButton`s without a tooltip (and so no screen-reader label): `ErrorBanner` close, vehicle-picker clear, assistant sheet close, server-history refresh ×2. | H |
| A4 | Touch targets below 44 px: `VisualDensity.compact` buttons (~40 px), the live-data star (30–38 px), `_MenuChip` (34 px), the notification "ask assistant" link (~20 px, nested inside another `InkWell`), the home status pill (~22 px). | H |
| A5 | Status shown by colour alone: connection-card phase steps, home metric tiles (fixed green/red colours that look like a status), assistant sensor cards, thumbs up/down state. | M |
| A6 | Fixed heights clip with large text: `SizedBox(height: 44/46)` around long button labels, the quick-scan grid `childAspectRatio` + `Spacer`, ToolsHub aspect 1.05, a fixed 50 px AppBar bottom (live data), a fixed 92 px score ring. | M |
| A7 | No `liveRegion` announcements for scan progress, new assistant messages or connection changes. | M |
| A8 | Reduced motion: honoured by the shared motion widgets but not by `scrollInto` or the splash. There is no in-app "reduce motion" option. Animations are never reduced while the vehicle is moving. | M |

### 3.7 RTL and localisation

| # | Finding | Sev |
|---|---|---|
| R1 | Directionality is forced to RTL in `MaterialApp.builder`. Shared widgets mostly use directional APIs, and DTC codes, VINs and raw frames are correctly rendered LTR. | — |
| R2 | **There is no localisation layer.** About 3,000 Arabic strings are hard-coded in widgets, and `en` is in `supportedLocales` without translations. The spec (§12) asks to reuse the existing localisation architecture, but none exists beyond `flutter_localizations`. Migrating every string to ARB files is a separate, large task, so it is **recorded as a remaining issue** rather than half-done. New components use directional APIs so that an English/LTR build works when strings are extracted. A test renders the shared components in LTR. | M |
| R3 | `vehicle_health_record_screen` uses `DateFormat.yMd()` without the Arabic locale and shows raw ISO strings. Its widget test asserts those raw formats, so humanising them needs a test update. | L |

### 3.8 Performance

| # | Finding | Sev |
|---|---|---|
| P1 | `AppScope` is an `InheritedNotifier`. Every screen that reads `context.controller` in `build` rebuilds entirely on every `notifyListeners`, including each live-data poll (2 s) and scan-progress tick. Acceptable at the current rates. Changing state management is out of scope (§16: preserve architecture). Mitigations: `RepaintBoundary` around painters, cached history lists, animations that never trigger controller rebuilds. | M |
| P2 | Expensive work in `build`: live-data `_HistoryIndex` regroups every health reading per build; the scanner regroups DTCs and sorts Mode 06 per tick; `DateFormat` is constructed per card in health and history. | L |
| P3 | Live data runs a 1 s `setState` ticker for the whole screen (for "ago" labels). It stops when the tab is hidden thanks to `TickerMode`, but `_syncTicker` is called from `build`. | L |
| P4 | Assistant markdown is re-parsed on every streamed delta. Acceptable for current message sizes. | L |

### 3.9 Bugs found during the audit (UI-level)

| # | Bug | Sev |
|---|---|---|
| B1 | Home status pill tap does nothing on the dashboard (N5). | M |
| B2 | Assistant: loading older messages prepends them, so the "new message" check fires and the list jumps to the bottom. | M |
| B3 | Assistant `_IssueView` retry is never shown (S5). | H |
| B4 | Trips: if `stopTrip` returns null, `_stopping` is never reset and the stop button stays disabled. | M |
| B5 | Markdown: link labels are underlined but not tappable (the URL is dropped); `![alt](url)` renders as "!alt" underlined; `_snake_case_` words become italic. | L |

---

## 4. Improvement plan (in implementation order)

1. **Tokens.** Add `lib/theme/app_tokens.dart` (spacing, radius, type scale, sizes, elevation, breakpoints), exported from `app_colors.dart` so every screen already has it. Add dark-mode semantic colours, `info`/`maintenance`/`accent`, `StatusTone` (colour + icon + label), and `AppColors.readable()` so shared widgets fix dark-mode contrast centrally.
2. **Theme.** Extend `AppTheme` with a full text theme on the token scale, plus dialog, segmented button, checkbox, radio, icon button (48 px targets), tooltip, expansion tile, tab bar, FAB, badge, popup menu and slider themes. Clamp text scaling to 1.6× so large text works without breaking dense layouts.
3. **Motion.** Extend `app_motion.dart` with `AnimatedNumber`, `AnimatedProgressBar`, `ScoreRing`, `MotionSwitcher`, `MotionExpandable`, `PulseDot`, `ScanPulse`, `SuccessCheck`, a shimmer `MotionSkeleton` and `SkeletonList`, a haptics policy, and sheet/dialog animation styles. One motion policy in `main.dart`: OS reduce-motion **or** the in-app option **or** the vehicle moving (fresh speed ≥ 5 km/h) disables non-essential animation.
4. **Shared components.** Upgrade `ErrorBanner` (friendly message plus optional technical details), `EmptyState` (state presets: offline, Bluetooth off, backend unavailable, unsupported, insufficient data, permission, success; optional retry), `DiagTag`/`DiagNotice`/`StatusPill` (readable colours, tone icons), a confirmation dialog helper, and a friendly error mapper.
5. **Mechanical migration.** Replace literal font sizes and radii in screens and widgets with tokens (sub-12 sizes rise to the scale minimum). Done by script, then checked with `flutter analyze` and the tests.
6. **Navigation.** `PopScope` back-to-Home, an adaptive `NavigationRail` on wide screens, re-tap scroll-to-top, badge semantics, haptics, and a max content width.
7. **Screens.** Each screen gets its §6 items, prioritised by user value: fault progressive disclosure, scanner hierarchy and leave warning, dashboard status/alerts, live-data animated values and repaint fixes, health/maintenance/baseline animated indicators, assistant retry/unavailable state and message motion, report categories, device Bluetooth-off CTA and confirmations, settings motion/haptics options.
8. **Tests and docs.** New widget tests for the components and changed screens (light/dark, RTL/LTR, reduced motion, large text, 320–360 px widths). Write the deliverable docs.

**Out of scope or needing the user's decision:** removing the "مؤقت" home page (N6); full ARB localisation (R2); replacing `InheritedNotifier` state management (P1); deleting any screen or feature.
