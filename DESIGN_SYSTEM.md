# DriveScope Design System

The app's single visual language. It extends the theme that already existed (`AppColors`, `Palette`, `AppTheme`, `AppMotion`, `common.dart`, `diagnostic_common.dart`); no parallel system was created.

| Concern | Source of truth |
|---|---|
| Colours, semantic tones | `lib/theme/app_colors.dart` (`AppColors`, `Palette`, `StatusTone`) |
| Spacing, radius, type scale, sizes, elevation, breakpoints | `lib/theme/app_tokens.dart`, exported by `app_colors.dart`, so every screen that imports the palette already has the tokens |
| Material component theming | `lib/theme/app_theme.dart` (`AppTheme.light()` / `AppTheme.dark()`) |
| Motion | `lib/widgets/app_motion.dart`. See `ANIMATION_GUIDELINES.md` |
| Shared components | `lib/widgets/common.dart`, `lib/screens/diagnostic_common.dart` |
| App-wide policies (reduce motion, text-scale cap, haptics, wide screens) | `AppPolicies` in `lib/main.dart` |

Rule: **screens must not introduce literal colours, font sizes, radii or shadows.** If a value is missing, add a token first. The ~505 literal font sizes and 56 literal radii that existed were migrated to tokens by script. The only remaining literal font size is inside PDF code (`pw.TextStyle`), which uses the PDF package's own units.

---

## 1. Colour

### 1.1 Brand and neutrals

| Token | Light | Dark | Use |
|---|---|---|---|
| `primary` / `Palette.onPrimary` | `#526D82` | `#9DB2BF` | Brand, text links, inputs, secondary (outlined/text) buttons, icons |
| `secondary` | `#9DB2BF` | — | Secondary accents |
| `accent` / `Palette.accent` | `#3E8E9E` | `#7FCAD6` | Categorical accents (charts) |
| `background` | `#F5F7FA` | `#172432` | Scaffold |
| `card` | `#FFFFFF` | `#27374D` | Cards, sheets, dialogs |
| `surface` | `#F5F7FA` | `#344C60` | Inputs, inset panels |
| `border` | `#DDE6ED` | `#526D82` | Card borders, dividers, tracks |
| `text` | `#27374D` | `#F5F7FA` | Primary text |
| `textMuted` | `#526D82` | `#CCD9E1` | Secondary text |
| `Palette.disabled` | `textMuted` at 55 % | same | Disabled icons and text |

### 1.1a Action accent (`AppAccentColor`, `lib/theme/app_colors.dart`)

One centralized, vibrant accent for **actions and selected states only**. It does not replace `primary`, the semantic colours, or the dark-mode surfaces. All of it comes from `AppAccentColor.light` / `.dark` (or `AppAccentColor.of(context)`); no hex values appear in components.

| Token | Light | Dark | Use |
|---|---|---|---|
| `accentColor` (`AppAccentColor.base`) | `#FE7743` | `#FE7743` | Filled/elevated buttons, FAB, primary card actions (welcome «الاتصال بالجهاز», quick AI send) |
| `onAccentColor` | `#27374D` | `#27374D` | Text/icons on `accentColor` (navy, not white) |
| `accentPressedColor` | `#F06A38` | `#F06A38` | Pressed fill (transient) |
| `accentContainerColor` | `#FFECE5` | `#5B464B` | Navigation indicator, selected segments/chips, quick-tool icon backgrounds |
| `accentForegroundColor` | `#B8461A` | `#FE7743` | Accent text/icons on page backgrounds: selected nav icon/label, «عرض المزيد» buttons, carousel active indicator, radio |
| `accentControlColor` / `onAccentControlColor` | `#B8461A` / white | `#FE7743` / `#27374D` | Selected switch track, checkbox, slider |
| `accentBorderColor` | `#B8461A` at 60 % | `#FE7743` at 60 % | Borders of accent outlined buttons |
| `accentDisabledColor` / `onAccentDisabledColor` | `#E6EAEF` / `#526D82` | `#34465A` / `#CCD9E1` | Disabled accent actions |

**Source:** Color Hunt palette [`#FE7743 #273F4F #447D9B #D7D7D7`](https://colorhunt.co/palette/fe7743273f4f447d9bd7d7d7) (tagged Orange/Navy/Blue/Grey). Its neutrals mirror DriveScope's own palette (`#273F4F` ≈ `#27374D`, `#447D9B` ≈ `#526D82`, `#D7D7D7` ≈ `#DDE6ED`), which is itself the Color Hunt palette `#27374D #526D82 #9DB2BF #DDE6ED`.

**Why this colour.** Orange is the complement of the brand's slate blue (hue about 206°), so actions stand apart from `primary`. Candidates from the same research:
- **Amber `#FAB95B`** (with `#547792`): rejected. Its hue (35°) matches the **warning** colour (36°), so actions would read as warnings.
- **`#FF5722`** (with `#303841`): rejected. Navy text on it only reaches 3.82:1.
- **`#F87B1B`** (with `#11224E`) and **`#F2842F`** (with `#253C6D`): acceptable contrast, but at 26° they sit nearer warning.
- **`#FE7743`**: chosen. At 17° it is furthest from warning, and it is clearly distinct from the error colour (deep brick `#B84A4A`, 0°, low brightness).

**Contrast (WCAG 2.x; asserted in `test/tools_navigation_accent_test.dart`):**
- navy on accent: 4.56:1 (AA text);
- white on accent: 2.65:1, which is why white is not used on it;
- `#B8461A` on white / page background: 5.34 / 4.98:1;
- `#FE7743` on dark background / card: 5.94 / 4.56:1;
- selected icon on indicator: 4.68:1 (light) and 3.28:1 (dark), both at least 3:1;
- switch/checkbox: light `#B8461A` against the card 5.34:1 with a white glyph at 5.34:1; dark `#FE7743` against the card 4.56:1 with a navy glyph at 4.56:1;
- the pressed fill gives navy text 3.92:1, but it only shows while a finger is down.

**Rules.**
- Use the accent for actions and selected states, not for statuses, and use at most one accent action per card.
- Secondary actions stay on `primary` (outlined/text buttons).
- Never use the accent for a fault, warning or health value.

### 1.2 Semantic colours

Each semantic colour has a light value and a separate dark value. Contrast is at least **4.5:1** on the card colour in both themes; `test/ui_design_system_test.dart` checks this.

| Meaning | Light (`AppColors.*`) | Dark (`AppColors.*OnDark`) | `StatusTone` | Icon |
|---|---|---|---|---|
| Critical fault / failure | `error #B84A4A` | `#F08A8A` | `critical` | `error_rounded` |
| Warning / needs attention | `warning #9A6414` | `#E8B464` | `warning` | `warning_amber_rounded` |
| Healthy / success | `success #3A7D5C` | `#7CC9A0` | `healthy` | `check_circle_rounded` |
| Information | `info #2F6F9F` | `#8CC4EC` | `info` | `info_rounded` |
| Maintenance | `maintenance #6B5CA5` | `#B9ADEB` | `maintenance` | `build_circle_rounded` |
| Unavailable / disabled / unknown | `textMuted` | `textMuted` | `neutral` | `remove_circle_outline_rounded` |

How the semantic categories map:
- **Connection status:** connected = healthy, connecting/scanning/reconnecting = warning plus a pulsing dot, error = critical, disconnected = neutral (`StatusPill.colorOf`).
- **Diagnostic results:** system with no faults = healthy only; fault detected = critical; inspection required = warning; unsupported / not scanned / communication failed = neutral (`VehicleSystemsList.stateColor`).
- **Fault severity:** `severityToneOf(severity, percentage)` maps the analysis service's text or percentage. With no data it returns `neutral` and never invents a severity.
- **Health status:** good = success, attention = info, warning = warning, critical = error, insufficient data = secondary.

**Never colour alone.** Every tone has an icon and a text label (`StatusTone.icon`, `StatusTone.label`). Status chips (`DiagTag`, `SeverityTag`, `StatusPill`), connection steps and the overview stats all carry an icon, and their semantics labels include the state.

**Dark mode is handled centrally.** `AppColors.readable(color, isDark:)` / `Palette.readable(color)` swaps any semantic colour for its dark-mode variant. The shared components (`DiagTag`, `DiagNotice`, `DiagInfoRow.valueColor`, `SectionHeader`, `DiagCard`, `MetricTile`, `ActionTile`) call it on every colour they receive. As a result, screens that still pass `AppColors.error` are readable in dark mode without changes. New code should use `palette.error` and the other `palette.*` colours directly.

### 1.3 Tints

`palette.tint(color, [alpha])` is the standard background behind a coloured icon or chip: 10 % in light mode and 14 % in dark.

---

## 2. Typography

Fonts: **Inter** for Latin text and digits (DTC codes, VINs, readings) with a **Tajawal** fallback for Arabic glyphs. Both are bundled in `assets/fonts`.

| Token (`AppFontSize`) | px | Text theme | Use |
|---|---|---|---|
| `tick` | 10 | — | Chart axis ticks and gauge edge labels **only** |
| `micro` | 11 | `labelSmall` | Chips, badges, tag text |
| `caption` | 12 | `bodySmall`, `labelMedium` | Secondary lines, notes |
| `bodySmall` | 13 | — | Dense body inside cards |
| `body` | 14 | `bodyMedium`, `titleSmall`, `labelLarge` | Body text, buttons |
| `title` | 16 | `titleMedium`, `bodyLarge` | Card and section titles |
| `titleLarge` | 18 | `titleLarge`, `headlineSmall`, app bar | Screen titles |
| `headline` | 20 | `headlineMedium` | Prominent numbers |
| `display` | 24 | `displaySmall` | Main readings |
| `displayLarge` | 28 | `displayMedium` | Large readings |
| `hero` | 34 | `displayLarge` | Health score |

- Weights: 400 body, 600 labels, 700 titles, 800 card titles and emphasised values, 900 hero numbers.
- Line height: `AppTypeScale.arabicHeight` = 1.45 for Arabic body text.
- **Dynamic type:** every size scales with the OS text size, capped by `AppTypeScale.maxTextScale` (1.6×) in `AppPolicies`, so dense diagnostic layouts stay usable. Layout components adapt to large text:
  - `DiagInfoRow` stacks the label above the value when narrow or scaled.
  - `AdaptiveTileGrid` sizes tiles to their content (no fixed aspect ratio).
  - The bottom bar grows with the text scale.
- **Mixed content:** technical values (VIN, DTC, hex frames, commands) are forced LTR and monospace (`DiagInfoRow(ltr: true)`, `DtcCodeBadge`). Units choose their direction with `LiveGauge.unitDirection`.

---

## 3. Spacing, radius, elevation, sizes

| `AppSpace` | xxs 2 · xs 4 · sm 8 · md 12 · lg 16 · xl 20 · xxl 24 · xxxl 32 · huge 48 · screen 16 |
|---|---|
| `AppRadius` | xs 4 · sm 8 · md 12 (chips, inputs, buttons, small panels) · lg 16 (cards) · xl 20 (dialogs) · xxl 24 (sheet top) · pill 100 |
| `AppElevation` | `level1` (cards in light mode) and `level2` (hero, raised surfaces). In dark mode borders replace shadows. |
| `AppSizes` | `minTouchTarget` 48 · icons 14/16/20/24 · `iconBadge` 38 |

Legacy names stay as aliases: `kRadius` = `AppRadius.lg`, `kRadiusSmall` = `AppRadius.md`, `kScreenPadding` = 16/8/16/24.

---

## 4. Components

| Component | Where | Standard |
|---|---|---|
| **Buttons** | `AppTheme` | Elevated/Filled = primary action, Outlined = secondary, Text = tertiary. Minimum 48 px tall and no fixed heights, so long labels wrap instead of clipping. Destructive confirm buttons use `palette.error`. |
| **Icon buttons** | `AppTheme.iconButtonTheme` | 48 × 48 target. **A tooltip is required**: it is the screen-reader label. |
| **Cards** | `Card` / `DiagCard` | Radius 16, 1 px border, `level1` shadow in light mode. `DiagCard` has an icon badge, title, subtitle and optional `trailing`; with `onTap` the whole card becomes tappable with press feedback. |
| **Tiles** | `ActionTile` + `AdaptiveTileGrid` | Icon, title and subtitle. When disabled the tile shows `disabledReason` instead of disappearing. The grid picks its column count from the available width. |
| **Status** | `StatusPill`, `DiagTag`, `SeverityTag`, `PulseDot` | Icon + text + tone. The pill pulses only while connecting or scanning. |
| **Notices** | `DiagNotice` (info/warning, optional `onDismiss` and `action`) and `ErrorBanner` (error) | `ErrorBanner` shows `FriendlyError.from(message)` first, puts the raw text behind "التفاصيل التقنية", and offers an optional "إعادة المحاولة". |
| **States** | `EmptyState`, `EmptyState.kind(StateKind…)` | Presets: empty, error, offline, bluetoothOff, vehicleDisconnected, backendUnavailable, unsupported, insufficientData, permissionRequired, success. Each preset has a fixed icon and tone, an optional retry and an optional action. |
| **Loading** | `MotionSkeleton`, `SkeletonList` | Skeletons for content loading. A small inline spinner is only for button-level work. |
| **Inputs** | `InputDecorationTheme` | A visible `labelText`, with the hint as an example. Errors appear under the field in `palette.error`. Search fields have a clear button with a tooltip. |
| **Dialogs** | `confirmAction()`, `confirmDisconnect()` | Cancel comes first and has autofocus. The destructive action is red and names what will happen. Returns true only on an explicit confirm. |
| **Bottom sheets** | `BottomSheetThemeData` + `AppMotion.sheetStyle` | Drag handle, top radius 24, `SafeArea`, scrollable when content can be long, `viewInsets` padding for the keyboard. |
| **Feedback** | `showFeedback(message, tone:)`, `showResultSheet` | Snackbar with a tone icon and a matching haptic. The result sheet shows `SuccessCheck` or an error badge. |
| **Progressive disclosure** | `MotionExpandable` | Technical detail (raw frames, API fields, ECU ids, freeze frame) sits behind an expander that is collapsed by default. |
| **Codes** | `DtcCodeBadge` | LTR monospace. Tapping copies the code; the screen-reader label says so. |

### Error-message rule
Raw exception text, HTTP codes, endpoint paths and file names never appear as the main message. `FriendlyError.from(raw)` does three things:
- keeps an Arabic sentence that is already clear;
- maps network, timeout, 404/501, 401/403, 5xx, Bluetooth and format errors to plain language, keeping any meaningful Arabic prefix ("تعذر تحميل السجل: …");
- returns the original text as `details` for troubleshooting.

---

## 5. Charts and data visualisation

| Visual | Component | Rules |
|---|---|---|
| Health score | `ScoreRing` | Tweens to the real score. `null` shows "—" and an empty ring, never 0. The caption gives context ("من 100"). Semantics: "مؤشر الصحة: 72 من 100". |
| Progress / completeness / maintenance | `AnimatedProgressBar` | A value between 0 and 1 is tweened from the previous real value. `null` + `busy` = indeterminate. `null` alone = empty track ("not declared", distinct from 0 %). Semantics value is "50%". |
| Live gauge | `LiveGauge` | Scaled to the PID's physical range; no "healthy" bands are invented. The number shows the real value immediately and only the arc glides (`AppMotion.value`, 320 ms). Stale readings turn muted, out-of-range readings turn red, and both have a text badge. |
| Line chart | `LiveLineChart` | Real time axis. Min/max labels, a dashed mean line labelled "متوسط". Touching or dragging selects the **nearest real reading** and shows its value, unit and time; values are never interpolated. |
| Sparkline | `SensorSparkline` | Compact trend with min/mean/max reference lines. |
| Baseline deviation | `_DeviationBar` (baseline screen) | Reference in the centre, signed deviation marker on a ±50 % **display** scale (clipped with an arrow beyond it). Numeric direction stays LTR in Arabic too. |
| Maintenance summary | `_SummaryStrip` | Counts for overdue, due now, upcoming and on time, each with a tone icon and label. |

Charts always use real data. Missing, unsupported or stale data is stated in words ("بيانات غير كافية", "غير مُعلن", "قديمة") and never filled with placeholder values.

---

## 6. Responsive rules

| Width | Layout |
|---|---|
| < 600 (`compact`) | Bottom `NavigationBar`, single column, grids of 2–3 tiles |
| 600–839 (`medium`) | Same, with more grid columns (`AdaptiveTileGrid` chooses by width) |
| ≥ 840 (`expanded`) | `NavigationRail` on the start side (right in Arabic). The same five destinations, so it is one navigation system shown two ways. |
| > 1100 | The whole app is centred in a 1100 px column (`AppPolicies`). `MediaQuery.size` is narrowed accordingly. |

Also:
- No hard-coded screen sizes.
- Sheets cap their height at 85 % and scroll.
- Safe areas are respected.
- Text scaling is tested up to 1.6× at 320 px in RTL and LTR (`ui_design_system_test.dart`).

---

## 7. Accessibility standards

- Text contrast is at least 4.5:1 (semantic colours are tested). Large numbers and icons are at least 3:1.
- Touch targets are at least 48 px through the theme. Custom targets such as the favourite star, the overview rows and the status pill are at least 44 px.
- Every icon-only control has a tooltip. Custom tappables have `Semantics(button: true)` and a label. Headers have `Semantics(header: true)`.
- Status changes use live regions: connection pill, scan progress, dashboard status line, error banners, completed assistant answers.
- Painted widgets (gauges, rings, charts, step indicators) have semantic labels with the real value and its state.
- Reduce motion is honoured: OS setting, in-app option, and automatic reduction while driving. See `ANIMATION_GUIDELINES.md`.
- Haptics are optional (Settings) and never the only feedback.

---

## 8. Usage checklist for new UI

1. Colours come from `palette.*` or `StatusTone`, sizes from `AppFontSize`, spacing from `AppSpace`, radii from `AppRadius`.
2. Use existing components first (`DiagCard`, `DiagInfoRow`, `DiagTag`, `DiagNotice`, `EmptyState.kind`, `ErrorBanner`, `ActionTile`, `MotionExpandable`).
3. Every data screen has loading (skeleton), empty, error (friendly + retry) and, where relevant, offline / Bluetooth / backend-unavailable states.
4. Destructive actions go through `confirmAction(destructive: true)`.
5. Icon buttons have tooltips; status always has an icon and text.
6. Animations use `AppMotion` tokens and must not change, delay or invent values.
