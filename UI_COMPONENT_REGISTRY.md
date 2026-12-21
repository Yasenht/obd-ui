# UI Component Registry — DriveScope

This file is the reference for asking for UI changes by name, for example "Modify `VehicleOverviewCarousel`" or "Change the animation of `VehicleOverviewPageIndicator`". Every name below is a real Dart class, function or widget key in the code, so it can be found with a search.

Keep this file up to date whenever one of these components is added, renamed or changed.

Status values used below:
- **New**: added in the task named.
- **Modified**: an existing component that changed.
- **Reused**: an existing component used as is.

Last updated: 2026-12-20 (`DRIVING_MODE_3D_REDESIGN_IMPLEMENTATION_REPORT.md`, on top of `AUTHENTICATION_AND_FLEET_MANAGEMENT_IMPLEMENTATION.md`, on top of `AI_DIAGNOSTICS_AND_ASSISTANT_ENHANCEMENTS.md`, on top of `TRIP_ROUTE_AND_TELEMETRY_ENHANCEMENTS.md`, on top of `SMART_WELCOME_AND_ODOMETER_SYNCHRONIZATION.md`, on top of `TOOLS_NAVIGATION_AND_ACCENT_COLOR_ENHANCEMENTS.md`, on top of `HOME_SCREEN_AI_AND_NAVIGATION_ENHANCEMENTS.md`, `HOME_SCREEN_VEHICLE_OVERVIEW_CAROUSEL.md` and `HOME_SCREEN_HERO_CARD_REDESIGN.md`).

---

## Home screen map

The owner asked for no screenshots or videos, so this numbered diagram replaces the annotated screenshot. Numbers match the sections below. Arabic is the default (right to left); English mirrors left/right.

```
┌──────────────────────────────────────────────┐
│ ⑳ HomeNotificationBell ㉑ HeaderHistoryButton ⑲ HomeConnectionBadge  DriveScope │  ← AppBar
├──────────────────────────────────────────────┤
│ ⑱ Welcome card (_DashboardHero)  — only while not connected  │
│    [ home-connect-button ]   [ إدارة الأجهزة ]               │
├──────────────────────────────────────────────┤
│ ㉟ SmartWelcomeBackCard — only after 48 h away               │
│    [ ㊱ تحديث العداد ]  [ ㊲ بيانات السيارة ]   ㊳ لاحقاً      │
├──────────────────────────────────────────────┤
│ ⑰ HomeVehicleCard (full-bleed hero)                          │
│   ┌ ㉒ VehicleHeroImage in ㉓ VehicleHeroImageContainer ┐     │
│   │ ✎ ⇄ (_HeroAction ×2)        badge         │              │
│   │                         nickname / make   │              │
│   └───────────────────────────────────────────┘              │
│   odometer                                                   │
│   [ عرض المزيد ▾ ] year · VIN (copy) · specs · history ×2     │
├──────────────────────────────────────────────┤
│ ① VehicleOverviewCarousel  (swipe ← →)                       │
│   ② VehicleOverviewPageIndicator (المقاييس│الحالة│الصيانة)    │
│   ┌ page 1 ③ FavoriteLiveGaugesPage ──────────┐              │
│   │ header + ⑥ OpenLiveDataButton             │              │
│   │ ④ FavoriteSensorGaugeCard × n             │              │
│   │   or ⑤ FavoriteGaugesEmptyState           │              │
│   ├ page 2 ⑦ VehicleHealthStatusPage ─────────┤              │
│   ├ page 3 ⑧ MaintenanceOverviewPage ─────────┤              │
│   │ ⑨ Overdue │ ⑩ Upcoming │ ⑪ Healthy        │              │
│   │ ⑫ MaintenanceItemCard × ≤3                │              │
│   │ ⑬ ViewMoreMaintenanceButton               │              │
│   └───────────────────────────────────────────┘              │
├──────────────────────────────────────────────┤
│ ㉚ HomeQuickToolsSection: ㉛ QuickToolCard ×3                 │
│    (ComprehensiveScan · MaintenanceCenter · Trips)           │
│    ㉜ ViewAllToolsButton «عرض المزيد» → Tools tab            │
├──────────────────────────────────────────────┤
│ ㉔ QuickAIConversationBar  (fixed, does not scroll)          │
│   ㉕ icon ✦  ㉖ «اسأل عن سيارتك...»            ㉗ ↑ button    │
├──────────────────────────────────────────────┤
│ ㉘ BottomNavigationBar: الرئيسية · الأعطال ·                   │
│    ㉝ ToolsNavigationTab «الأدوات» (→ ㉞ AllToolsScreen) ·      │
│    الصحة · ㉙ AINavigationTab «المساعد الذكي» · الإعدادات      │
└──────────────────────────────────────────────┘
```

---

## Vehicle overview carousel (new)

Source: `lib/screens/home_widgets/vehicle_overview_carousel.dart`, unless stated otherwise. Strings are Arabic and English through the file's private `_Strings` helper, which follows the app locale.

### ① `VehicleOverviewCarousel`
- **Arabic / English:** دوّار نظرة المركبة / Vehicle overview carousel
- **Status:** New
- **Location / parent:** Home, directly below `HomeVehicleCard`. Parent: `HomeScreen` (`lib/screens/home_screen.dart`) inside a `MotionEntrance`.
- **Responsibility:** Three horizontally swipeable pages in a fixed order: favorites, health, maintenance.
  - Swiping snaps to a page. Neighboring pages scale to 94 % and fade while moving, so the cards separate mid-swipe.
  - The carousel height follows each page's measured natural height during the swipe, and animates (260 ms) when a page's content changes.
  - There is no auto-rotation. A page change gives selection haptics. Under Reduced Motion, pages slide without scaling and indicator taps jump.
- **Services / data:** None directly; each page reads its own source.
- **Actions:** Swipe; tap the indicator.

### ② `VehicleOverviewPageIndicator`
- **Arabic / English:** شريط التبديل فوق البطاقات / Switch above the cards
- **Status:** Modified (2026-12-17): a three-part switch above the cards instead of dots below them
- **Source:** `lib/screens/home_widgets/vehicle_overview_carousel.dart`
- **Responsibility:** Names the three pages. The highlight follows the swipe position, and tapping a part opens its page. Keys `carousel-indicator-0..2`. Height 48.

### ③ `FavoriteLiveGaugesPage`
- **Arabic / English:** صفحة المقاييس المفضلة / Favorite gauges page
- **Status:** New
- **Location / parent:** Carousel page 1.
- **Responsibility:** Shows every Live Data favorite (up to `LiveDataScreen.maxFavorites` = 6) in a 2–3 column grid.
  - The header shows the collection state: "Live", "Waiting for readings", or "Not collecting now — showing last saved readings".
  - A 5-second clock refreshes the "x s ago" and stale labels only. It skips when the tab is hidden and never sends OBD requests.
- **Services:** `AppController` (central live collection).
- **Data sources:**
  - `favoriteLiveKeys` and `liveValue(key)`;
  - `liveEnabled`, `liveSessionStartedAt` and `AppController.liveStaleAfter`;
  - ordering from `LiveDataScreen.orderedFavorites` (shared with Live Data).
- **Actions:** `OpenLiveDataButton`; tapping a gauge opens Live Data; the star removes a favorite.

### ④ `FavoriteSensorGaugeCard`
- **Arabic / English:** بطاقة مقياس مفضّل / Favorite sensor gauge card
- **Status:** New public wrapper around Live Data's own favorite tiles (`_GaugeTile` and `_MissingGaugeTile`, which gained `compact` and `historical` options), so both screens use one design.
- **Source:** `lib/screens/live_data_screen.dart`
- **Location / parent:** `FavoriteLiveGaugesPage`. Keys: `favorite-gauge:<sensorKey>`.
- **Responsibility:** One `LiveGauge`: name, value, unit, the existing value animation, and the existing badges ("out of physical range", source).
  - Four states, so an old reading is never shown as live:
    - **live**;
    - **«قديمة»** (stale): collection is running but the value hasn't updated within 12 s;
    - **«آخر قراءة»** (last reading): from a previous session, or collection has stopped;
    - **«غير متاحة»** (unavailable): no value. Its reason reads «غير متاحة — لا جمع حي الآن», «غير مدعوم في هذه المركبة» or «لم يُقرأ بعد».
- **Data sources:** `AppController.liveValue`, `toggleFavoriteLive`.
- **Actions:** Tap → Live Data; star → remove from favorites.

### ⑤ `FavoriteGaugesEmptyState`
- **Arabic / English:** حالة عدم وجود مفضلة / No favorites empty state
- **Status:** New
- **Responsibility:** Star icon, title, a short explanation (star sensors in Live Data, up to 6), and `OpenLiveDataButton` (prominent variant).

### ⑥ `OpenLiveDataButton`
- **Arabic / English:** زر فتح البيانات الحية / Open Live Data button
- **Status:** New
- **Responsibility:** Opens `LiveDataScreen`. Two forms:
  - a header link («البيانات الحية ›» / "Live data ›");
  - `prominent`: a filled tonal button («اختيار المقاييس المفضلة» / "Choose favorite gauges").
- **Details:** Key `open-live-data-button`; press scale through `MotionPress`.

### ⑦ `VehicleHealthStatusPage`
- **Arabic / English:** صفحة حالة المركبة / Vehicle health status page
- **Status:** Reused. A thin wrapper around the existing `VehicleOverviewCard` with no redesign.
- **Source of the card:** `lib/screens/home_widgets/vehicle_overview.dart`
- **Responsibility:** The same score ring and the same fault, maintenance, notification and monitoring rows, colors and taps as before.
- **Changes to `VehicleOverviewCard` (Modified):**
  - Removed the «تفاصيل الاتصال والفحص» expandable from Home (task §6, owner's choice). That information remains in Device Management, History and Baseline.
  - Stat labels now shrink with an ellipsis, so the card fits a 320 pt screen.
- **Services / data:** `AppController` (`healthAssessment`, `dtcCodes`, `scannedDtcs`, `maintenanceCenter.dueSoon`, `notificationCenter`, `monitoringStatus`).

### ⑧ `MaintenanceOverviewPage`
- **Arabic / English:** صفحة ملخص الصيانة / Maintenance overview page
- **Status:** New
- **Location / parent:** Carousel page 3.
- **Responsibility:** Summarizes the Maintenance Center using its own classification (`MaintenanceDueStatus.state`) without recalculating anything. Enabled items only.
  - It shows data only when `maintenanceCenter.vehicleId` matches the selected vehicle; otherwise it shows a loading skeleton, so another vehicle's data never appears.
  - States: no vehicle selected, loading, no plan yet, summary.
  - Items with «بيانات غير كافية» (not enough data) get their own note and are **never** counted as healthy.
- **Services / data:** `AppController.maintenanceCenter` (`MaintenanceCenterController`). Colors, icons and remaining text come from the public helpers in `lib/screens/maintenance_center_screen.dart`: `maintenanceStateColor`, `maintenanceStateIcon`, `maintenanceCategoryIcon`, `maintenanceRemainingText`.
- **Actions:** Count cells, item cards and `ViewMoreMaintenanceButton` all open the Maintenance Center.

### ⑨ `OverdueMaintenanceSummary`
- **Arabic / English:** ملخص الصيانة المتأخرة / Overdue maintenance summary
- **Status:** New
- **Responsibility:** Count of overdue plus due-now items («تحتاج إجراءً» / "Needs action"), the same grouping as the Maintenance Center's "attention" list. Uses the error tone, an animated count, and taps through to the center.

### ⑩ `UpcomingMaintenanceSummary`
- **Arabic / English:** ملخص الصيانة القريبة / Upcoming maintenance summary
- **Status:** New
- **Responsibility:** Count of upcoming items («تقترب» / "Upcoming"), warning tone.

### ⑪ `HealthyMaintenanceSummary`
- **Arabic / English:** ملخص الصيانة السليمة / Healthy maintenance summary
- **Status:** New
- **Responsibility:** Count of items within their interval («ضمن الموعد» / "On schedule"). Items with unknown status are not included.

### ⑫ `MaintenanceItemCard`
- **Arabic / English:** بطاقة بند صيانة / Maintenance item card
- **Status:** New
- **Responsibility:** One priority item (overdue first, then upcoming, at most 3): category icon, title, state label, remaining distance or time based on the status's own basis, and a progress bar only when `progress` was calculated reliably.
- **Details:** Key `maintenance-item:<itemId>`. Tap opens the Maintenance Center.

### ⑬ `ViewMoreMaintenanceButton`
- **Arabic / English:** زر عرض المزيد للصيانة / View More maintenance button
- **Status:** New
- **Responsibility:** «عرض المزيد» / "View More". Opens the existing Maintenance Center through `openMaintenanceCenter(context)`; it does not create a separate screen.
- **Details:** Key `view-more-maintenance-button`.

---

## Other home components

### ⑭ `ToolsHub` (= `AllToolsGrid`)
- **Arabic / English:** شبكة كل الأدوات / All tools grid
- **Status:** Modified (tools task). It is no longer on Home.
- **Source:** `lib/screens/home_widgets/vehicle_overview.dart`
- **Responsibility:** A responsive `AdaptiveTileGrid` of all 14 tools from `appTools()`, each an `ActionTile` (= `ToolGridItem`, reused, with press scale). Keys `tool-grid-item:<id>`. The grid starts from the left in both languages (owner decision, 2026-12-17). The former «المزيد من الأدوات» expandable is replaced by showing all 12. Shown inside ㉞ `AllToolsScreen`.

### ⑰ `HomeVehicleCard`
- **Arabic / English:** بطاقة المركبة / Vehicle card
- **Status:** Modified in the hero-card task
- **Source:** `lib/screens/home_widgets/vehicle_card.dart`
- **Responsibility:** Full-bleed photo with nickname and make/model, switch-vehicle and edit-photo buttons (`_HeroAction`, keys `hero-switch-vehicle` and `hero-edit-image`) and the odometer. Year, VIN with copy, specs, Health and Diagnostic history buttons are inside a `MotionExpandable` (key `vehicle-card-more`), folded by default; its subtitle carries the VIN mismatch warning.

### ⑱ Welcome card (`_DashboardHero`)
- **Arabic / English:** بطاقة الترحيب / Welcome card
- **Status:** Modified in the hero-card task
- **Source:** `lib/screens/home_screen.dart`
- **Responsibility:** Shown only while not connected. Connect, connecting, failed and Retry states (key `home-connect-button`) plus "Manage devices". On a real connection it collapses into the badge (`WelcomeCollapseSlot` and `WelcomeFlightLayer` in `lib/screens/home_widgets/home_connection.dart`).

### ⑲ `HomeConnectionBadge`
- **Arabic / English:** شارة حالة الاتصال / Connection status badge
- **Status:** New in the hero-card task
- **Source:** `lib/screens/home_widgets/home_connection.dart`
- **Responsibility:** The real connection lifecycle. When the ECU is silent it shows «الجهاز متصل» (device connected). Tap opens Device Management.

### ⑳ `HomeNotificationBell`
- **Arabic / English:** جرس التنبيهات / Notification bell
- **Status:** Reused
- **Source:** `lib/screens/home_widgets/vehicle_overview.dart`
- **Responsibility:** Unread count; opens Notifications.

---

## AI entry points, header and navigation (`HOME_SCREEN_AI_AND_NAVIGATION_ENHANCEMENTS.md`)

### ㉒ `VehicleHeroImage`
- **Arabic / English:** صورة المركبة البطل / Vehicle hero image
- **Status:** New. Extracted from `HomeVehicleCard`; the overlays and buttons are unchanged.
- **Source:** `lib/screens/home_widgets/vehicle_card.dart`
- **Location / parent:** Top of `HomeVehicleCard` (`_VehicleContent`).
- **Responsibility:** The existing `VehicleImageCard` (custom photo → default image from the API → fallback icon), full card width with `BoxFit.cover`, bottom gradient, nickname and make/model, and the `hero-switch-vehicle` and `hero-edit-image` buttons.
- **Services:** `VehicleImageRepository` and `VehicleImageService` (through `VehicleImageCard`).

### ㉓ `VehicleHeroImageContainer`
- **Arabic / English:** حاوية صورة المركبة المتجاوبة / Responsive vehicle image container
- **Status:** New
- **Responsibility:** Sets the image height from the real width and screen size instead of a fixed height.
  - Aspect 3:2, larger than the previous 16:9. A 16:9 photo loses only about 8 % on each side, so the car body stays visible.
  - Clamped between 200 pt and 40 % of the screen height, with an absolute cap of 380 pt.
  - Size changes (rotation, window resize) animate over `AppMotion.card`; under Reduced Motion they apply at once.
  - `heightFor(width, screenHeight)` is public, for tests.

### ㉔ `QuickAIConversationBar`
- **Arabic / English:** شريط محادثة الذكاء السريع / Quick AI conversation bar
- **Status:** New
- **Source:** `lib/screens/home_widgets/quick_ai_bar.dart`
- **Location / parent:** `HomeScreen` `Scaffold.bottomNavigationBar`. It sits directly above the shell's `NavigationBar`, does not scroll, and the home list ends above it, so it covers no content and doesn't interfere with `VehicleOverviewCarousel` swipes. It respects the safe area on wide layouts without a bottom bar.
- **Responsibility:** A pill-shaped input look («اسأل عن سيارتك...» / "Ask about your vehicle...") with a press scale.
  - Tap → `openQuickAIConversation`:
    - `assistant.prepare(source: 'home_quick_bar')` starts a new conversation for the selected vehicle; history is kept.
    - It pushes the existing `AssistantConversationScreen(autofocus: true)` with a rise-and-fade transition; the composer is focused after the transition.
  - With no vehicle selected, it opens `AINavigationTab` instead.
  - Typing happens only in the assistant's own composer, so a message can't be lost or duplicated, and Home has no keyboard handling.
- **Routes:** `_QuickAIRoute` → `AssistantConversationScreen`; or `openAssistantTab`.
- **Services:** `AppController.assistant` (`VehicleAssistantController`), the existing backend-based AI. No new AI service.

### ㉕ `QuickAIConversationIcon` · ㉖ `QuickAIConversationInput` · ㉗ `QuickAIConversationButton`
- **Arabic / English:** أيقونة الذكاء / AI icon · نص الإدخال / Input placeholder · زر بدء المحادثة / Start conversation button
- **Status:** New. Same file as ㉔.
- **Responsibility:**
  - ㉕ Sparkles icon (`Icons.auto_awesome_rounded`) in a tinted circle.
  - ㉖ The placeholder text.
  - ㉗ A 38 pt arrow-up button (48 pt touch target), key `quick-ai-conversation-button`; same action as the bar.

### ㉑ `HeaderHistoryButton`
- **Arabic / English:** زر السجل في الترويسة / Header history button
- **Status:** New. History moved here from the bottom bar.
- **Source:** `lib/screens/home_widgets/quick_ai_bar.dart`
- **Location / parent:** `HomeScreen` AppBar actions, between `HomeConnectionBadge` and `HomeNotificationBell`.
- **Responsibility:** Pushes the existing `HistoryScreen` (its own AppBar provides back), with a 48 pt target, press scale and tooltip «السجل» / "History". Key `header-history-button`. The screen, its data and services are unchanged.

### ⑳ `HeaderNotificationsButton` → `HomeNotificationBell`
- **Status:** Reused. The requested name maps to the existing `HomeNotificationBell` (`vehicle_overview.dart`).

### ㉘ `BottomNavigationBar` → `MainShell`'s `NavigationBar`
- **Arabic / English:** شريط التنقل السفلي / Bottom navigation bar
- **Status:** Modified
- **Source:** `lib/screens/main_shell.dart` (`_destinations`, `MainShellState`)
- **Responsibility:** Same five-tab structure.
  - Index 3 is now `AINavigationTab`.
  - The selected icon pops (scale 0.82 → 1, `AppMotion.spring`, `card`) alongside the existing indicator animation; no pop under Reduced Motion.
  - Back from any tab other than Home returns to Home.
  - On wide screens the `NavigationRail` uses the same destinations.

### ㉙ `AINavigationTab`
- **Arabic / English:** تبويب المساعد الذكي / AI Assistant tab
- **Status:** New
- **Location / parent:** `MainShell`, index `kAssistantTabIndex` (3).
- **Responsibility:** «المساعد الذكي» / "AI Assistant" with a sparkles icon (`auto_awesome_outlined` / `auto_awesome_rounded`). Shows the existing `VehicleAssistantScreen(source: 'navigation_tab')`; no duplicate screen or route.
  - Built **lazily on first visit**, so no conversations or suggestions are requested from the backend at startup.
  - `openAssistantTab(context)` selects it from anywhere.
- **Services:** `VehicleAssistantController` through `AppController.assistant`.

---

## Tools, navigation and accent (`TOOLS_NAVIGATION_AND_ACCENT_COLOR_ENHANCEMENTS.md`)

### The 14 tools, now with `faults` and `health` (`appTools()` / `AppToolEntry`, `lib/screens/home_widgets/vehicle_overview.dart`)

This is the single source of the tool list. Each entry opens its existing screen through `AppToolEntry.open`.

| # | id | Arabic | English | Screen |
|---|---|---|---|---|
| 1 | `ai_assistant` | اسأل AI | Ask AI | `VehicleAssistantScreen(source: 'vehicle_dashboard')` |
| 2 | `maintenance_center` | مركز الصيانة | Maintenance Center | `MaintenanceCenterScreen` (`_MaintenanceRoute`) |
| 3 | `live_data` | البيانات الحية | Live Data | `LiveDataScreen` |
| 4 | `vehicle_systems` | أنظمة المركبة | Vehicle Systems | `VehicleSystemsScreen` |
| 5 | `comprehensive_scan` | الفحص الشامل | Comprehensive Scan | `DiagnosticScannerScreen` |
| 6 | `reports` | مركز التقارير | Reports | `ReportsCenterScreen` |
| 7 | `health` | الصحة | Health | `HealthScreen` |
| 8 | `trips` | الرحلات | Trips | `TripsScreen` |
| 9 | `baseline` | خط الأساس | Baseline | `BaselineScreen` |
| 10 | `faults` | الأعطال | Faults | `FaultsScreen`, with the fault count badge |
| 11 | `notifications` | التنبيهات | Notifications | `NotificationsScreen` (`buildNotificationsScreen`), with unread badge |
| 12 | `ai_analysis` | التحليل الذكي للجلسات | AI Session Analysis | `AiAnalysisScreen` |
| 13 | `device_management` | إدارة الجهاز | Device Management | `DeviceManagementScreen` |
| 14 | `sync` | المزامنة مع الخادم | Server Sync | `SyncStatusScreen` |

### ㉚ `HomeQuickToolsSection`
- **Arabic / English:** أدوات الرئيسية / Home quick tools
- **Status:** New. Replaces the full grid on Home.
- **Source:** `lib/screens/home_widgets/home_quick_tools.dart`
- **Location / parent:** `HomeScreen` list, after `VehicleOverviewCarousel`.
- **Responsibility:** Section header plus three equal-height cards in this order: `ComprehensiveScanToolCard` → `MaintenanceCenterToolCard` → `TripsToolCard` (`featuredToolIds`), then `ViewAllToolsButton`.

### ㉛ `QuickToolCard` · `ComprehensiveScanToolCard` · `MaintenanceCenterToolCard` · `TripsToolCard`
- **Arabic / English:** بطاقة أداة مميزة / Featured tool card (scan, maintenance, trips)
- **Status:** New. The three named cards are thin wrappers around `QuickToolCard`.
- **Responsibility:** Accent icon (`accentForegroundColor` on `accentContainerColor`), title and subtitle (two lines each, ellipsis), card border, press scale 0.96. Keys `quick-tool:<id>`. A tap opens the tool's existing screen.

### ㉜ `ViewAllToolsButton`
- **Arabic / English:** زر عرض كل الأدوات / View all tools button
- **Status:** New
- **Responsibility:** «عرض المزيد» / "View More": an accent outlined button (`accentForegroundColor` text, `accentBorderColor` border, press scale). Calls `openToolsTab(context)`, which switches to ㉝, so there is no second All Tools screen. Key `view-all-tools-button`.

### ㉝ `ToolsNavigationTab`
- **Arabic / English:** تبويب الأدوات / Tools tab
- **Status:** New
- **Source:** `lib/screens/main_shell.dart` (`kToolsTabIndex = 1`)
- **Responsibility:** «الأدوات» / "Tools", icon `grid_view_outlined` / `grid_view_rounded`. Shows ㉞.
  - Tab order: Home, Tools (1), Driving mode (`kDriveTabIndex = 2`), AI Assistant (`kAssistantTabIndex = 3`), Settings (4). The fault count badge sits on Tools.
  - **Six-tab spacing:** when a tab would get under 64 pt (e.g. 320 pt phones), `labelBehavior` becomes `onlyShowSelected`. Icons and 48 pt targets stay; unselected labels are hidden visually but still read by screen readers. On 390–402 pt phones all labels show.
  - The selected icon pops with the accent indicator.
- **Routes:** `openToolsTab` and `openAssistantTab` select a tab; `openFaults` and `openHealth` open a screen; there are no hard-coded numbers in screens.

### ㉞ `AllToolsScreen`
- **Arabic / English:** شاشة كل الأدوات / All tools screen
- **Status:** New (there was no existing one)
- **Source:** `lib/screens/all_tools_screen.dart`
- **Location / parent:** `MainShell` tab ㉝; also reached from ㉜.
- **Responsibility:** AppBar «الأدوات» / "Tools", a one-line description, and ⑭ `ToolsHub` (all 12) with an entrance animation.

### `AppAccentColor`
- **Arabic / English:** لون الإبراز المركزي / Centralized accent color
- **Status:** New
- **Source:** `lib/theme/app_colors.dart`; applied in `lib/theme/app_theme.dart`.
- **Responsibility:** The single source for the action accent (tokens, values, rationale and contrast in `DESIGN_SYSTEM.md` §1.1a).
  - Theme-level: filled/elevated buttons, FAB, switch, checkbox, radio, slider, navigation bar/rail indicator and selected icon/label, tab indicator, selected segments and chips.
  - Component-level: the welcome «الاتصال بالجهاز» button, `QuickAIConversationButton`, `ViewAllToolsButton`, `ViewMoreMaintenanceButton`, the active `VehicleOverviewPageIndicator` pill, and the `QuickToolCard` icons.
  - `colorScheme.primary`, the semantic status colors and the dark surfaces are unchanged.

---

## Welcome Back and odometer synchronization (2026-12-11)

Full behaviour: `ODOMETER_SYNCHRONIZATION_IMPLEMENTATION.md`.

### ㉟ `SmartWelcomeBackCard`
- **Arabic / English:** بطاقة العودة / Welcome back card
- **Status:** New
- **Source:** `lib/screens/home_widgets/smart_welcome_back_card.dart`
- **Location / parent:** `HomeScreen` list, above `HomeVehicleCard`. Takes no space when there is no message. Key `smart-welcome-back-card`.
- **Responsibility:** Title, message, last odometer line and three actions. Opens (260 ms) and closes (200 ms) with height and fade; instant under Reduced Motion.
- **Services / data:** `UserLastActiveTracker`, `WelcomeBackMessageService`, `AppController.canShowWelcomeBack` / `welcomeBackContext`.

### ㊱ `UpdateOdometerButton`
- **Status:** New. Opens the **existing** odometer dialog in the Maintenance Center (`openMaintenanceCenter(context, updateOdometer: true)`). Accent-filled when the message asks for a reading, outlined otherwise. Key `welcome-back-odometer`.

### ㊲ `UpdateVehicleDetailsButton`
- **Status:** New. Opens the **existing** `showVehicleSpecsEditor`. Key `welcome-back-vehicle`.

### ㊳ `DismissWelcomeBackButton`
- **Status:** New. «لاحقاً» / "Later". Key `welcome-back-later`.

### ㊴ `OdometerSyncStatusIndicator`
- **Arabic / English:** حالة مزامنة العداد / Odometer sync status
- **Status:** New
- **Source:** `lib/widgets/odometer_sync_widgets.dart`
- **Location:** Maintenance Center odometer card (icon + text); Home odometer tile (icon only, when waiting, failed or conflicting).
- **Services / data:** `AppController.odometerSyncState`, from the existing outbox.

### ㊵ `OdometerUpdateHistory`
- **Arabic / English:** سجل تحديثات العداد / Odometer update history
- **Status:** New
- **Source:** `lib/widgets/odometer_sync_widgets.dart`; opened by `showOdometerUpdateHistory` from the button `odometer-history`.
- **Responsibility:** Every change with value, difference, cause, time, reason and sync status; the conflict notice with `odometer-conflict-keep`.

### ㊶ `_OdometerDecreaseDialog`
- **Arabic / English:** تأكيد إنقاص العداد / Confirm odometer decrease
- **Status:** New
- **Source:** `lib/screens/maintenance_center_screen.dart`. Key `odometer-decrease-confirm`.

### ㊷ Services (no UI)

| Identifier | Source | Responsibility |
|---|---|---|
| `OdometerSynchronizationService` | `lib/services/odometer_synchronization_service.dart` | Adds trips to the odometer once; audit history; conflicts |
| `MaintenanceOdometerSyncHandler` | same file | Reads and writes the existing Maintenance Center history |
| `TripOdometerUpdateHandler` | `lib/services/trip_odometer_update_handler.dart` | Validates a finished trip |
| `OdometerConflictResolver` | `lib/services/odometer_conflict_resolver.dart` | Reference, coverage and conflict rules |
| `OdometerLedger`, `OdometerLedgerStore` | `lib/models/odometer_ledger.dart`, `lib/data/odometer_ledger_store.dart` | Persistent applied-trip records and history |
| `OdometerReadingSource` (brief) | existing `OdometerSource`, `lib/models/odometer.dart` | **Reused**; not duplicated |
| `UserLastActiveTracker`, `WelcomeBackPolicy` | `lib/services/user_last_active_tracker.dart` | Real user activity; 48 h threshold |
| `WelcomeBackMessageService` | `lib/services/welcome_back_message_service.dart` | Message templates |

---

## Trip route, trip details and page information (2026-12-11)

Full behaviour: `TRIP_ROUTE_AND_TELEMETRY_IMPLEMENTATION.md`.

### ㊸ `TripRouteScreen` · `TripRouteMap`
- **Arabic / English:** مسار الرحلة / Trip route
- **Status:** New
- **Source:** `lib/screens/trip_route_screen.dart`; opened by `openTripRoute`.
- **Responsibility:** Draws the recorded route to scale, with zoom and pan, a scale bar, distance, duration and a note when the route has gaps. North is up; it does not mirror in Arabic. Clear empty state when there is no route.
- **Data:** `TripRouteTrackingService.loadRoute`.

### ㊹ `TripStartMarker` · `TripEndMarker` · `FitTripRouteButton`
- **Status:** New. Same file. Markers stay the same size while zooming. Key `fit-trip-route`.

### `TripStreetLayer` · `TripStreetToggle`
- **Arabic / English:** خريطة الشوارع / Street map
- **Status:** New. `lib/screens/trip_street_layer.dart`, `lib/screens/trip_route_screen.dart`. Keys `trip-street-toggle`, `trip-street-consent`.
- **Responsibility:** Street tiles behind the route, inverted to gray in Dark Mode, with the credit line always visible. Service: `StreetTileService` (`lib/services/street_tile_service.dart`).

### ㊺ `ViewTripRouteButton`
- **Arabic / English:** عرض المسار / View Route
- **Status:** New. `lib/screens/trip_details_cards.dart`, inside `TripRouteSection`. Disabled, with the reason, when there is no route. Key `view-trip-route`.

### ㊻ `TripSummaryCard` · `TripOdometerSummaryCard` · `TripFuelSummaryCard`
- **Status:** New. `lib/screens/trip_details_cards.dart`, in `showTripDetails`.
- **Responsibility:** Distance, time and speed; start and end odometer and what was added; tank level before and after, fuel used, average.

### ㊼ `TripDataCompletenessIndicator` · `TripSyncStatusIndicator`
- **Status:** New. Same file. Recording, end reason, route, fuel and upload state.

### ㊽ `TripRoutesDeleteButton`
- **Arabic / English:** حذف كل المسارات / Delete all routes
- **Status:** Replaced `TripRouteConsentCard` (2026-12-16): routes are always recorded, so the switch and its question were removed. Same file; at the bottom of Trips when a route exists. Key `trip-route-delete-all`.

### ㊾ `PageInformationButton` · `PageInformationSheet` · `PageOperationPolicyContent`
- **Arabic / English:** معلومات الصفحة / About this page
- **Status:** New. `lib/widgets/page_information.dart`. Key `page-info:<page>`; pages listed in `PageInfo`.
- **Responsibility:** Last action in the app bar (left in Arabic). Page content in Arabic and English; `extra` adds sections from live data (Vehicle Health).

### `AssistantSendButton`
- **Arabic / English:** زر الإرسال / Send button
- **Status:** New (2026-12-16). `lib/widgets/assistant_components.dart`, in the assistant composer. Key `assistant-send-button`.
- **States:** ready (send icon); delivering (`creatingConversation`, `connecting`: «جارٍ الإرسال…» + ring); answering (ring + stop); cancelling (disabled). Accent fill in all states; width changes over `short` (none with reduced motion).

### ㊿ Services (no UI)

| Identifier | Source | Responsibility |
|---|---|---|
| `FreematicsGNSSService` | `lib/services/freematics_gnss_service.dart` | Reads the device's location |
| `TripRouteTrackingService`, `TripRouteFilter` | `lib/services/trip_route_tracking_service.dart` | Consent, sampling, filtering, saving |
| `TripLocationPoint`, `TripRoute`, `TripRoutePolicy` | `lib/models/trip_location.dart` | Point, gaps, rules |
| `TripRouteStorage` | `lib/data/trip_route_storage.dart` | Route files |
| `TripFuelConsumptionCalculator` | `lib/services/trip_fuel_consumption_calculator.dart` | Liters and L/100 km |
| `TripDisconnectHandler` | `lib/services/trip_disconnect_handler.dart` | Confirms lost contact |
| `TripFinalizationHandler` (brief) | existing `TripLogController._finalize` | **Reused** |
| `TripTerminationReason` (brief) | existing `TripEndReason` | **Reused**, two values added |

---

## Fault cards and AI answers (2026-12-11)

Full behaviour: `AI_DIAGNOSTICS_AND_ASSISTANT_IMPLEMENTATION.md`. Cards are in `lib/widgets/diagnostic_fault_card.dart` unless stated.

```
┌ DiagnosticFaultCard ─────────────────────────┐
│ FaultCodeHeader      P0171  name           › │
│ FaultSeverityBadge · FaultStatusBadge · ECU  │
│ FaultBriefDescription (≤ 2 sentences)        │
│ FaultLikelyCauses                            │
│ SuspectedComponentSection                    │
│ ┌ FaultRecommendedAction ─ next step ──────┐ │
│ └──────────────────────────────────────────┘ │
│ FaultRepairRecommendation                    │
│ FaultDetailsExpandButton «تفاصيل تقنية»    ⌄ │
└──────────────────────────────────────────────┘
```

| Identifier | Arabic label | Status | Responsibility |
|---|---|---|---|
| `DiagnosticFaultCard` | — | New | One card per code and ECU. `embedded` inside another card; `showHeader: false` in the details screen |
| `FaultCodeHeader` | — | New | Code (tap to copy) and name |
| `FaultSeverityBadge` | حرج، خطورة مرتفعة، تحذير، معلومة، خطورة غير محددة | New | Severity: icon, text and colour |
| `FaultStatusBadge` | مخزّن، معلّق، دائم… | New | Status, always neutral |
| `FaultBriefDescription` | — | New | Short explanation |
| `FaultLikelyCauses` | السبب المرجّح | New | At most two causes |
| `SuspectedComponentSection` | المكوّن المشتبه به | New | At most two components |
| `FaultRecommendedAction` | الخطوة التالية | New | Tinted box; red for "stop driving" |
| `FaultRepairRecommendation` | الإصلاح، الاستبدال | New | Repair, and the condition for replacing |
| `RelatedFaultsSummary` | قد تكون أعطالاً مرتبطة | New | Above the cards, at most two groups |
| `FaultDetailsExpandButton` | تفاصيل تقنية | New | All original analysis fields |
| `AIAssistantResponseRenderer` | التفاصيل والأدلة | New | `lib/widgets/ai_assistant_response_renderer.dart`. Short answer, the rest folded. `more` (2026-12-16): what follows the answer, folded with the evidence behind «إظهار المزيد» |
| `AssistantDtcCardView` | — | Modified | Adds cause, component and next step when sent |
| `FaultDetailsScreen` | — | Modified | Summary first; `ecuId` picks the ECU |

| Service (no UI) | Source |
|---|---|
| `DTCAnalysisResponseMapper` | `lib/services/dtc_analysis_response_mapper.dart` |
| `DtcComponentGuide` | `lib/services/dtc_component_guide.dart` |
| `RelatedFaultsAnalyzer` | `lib/services/related_faults_analyzer.dart` |
| `AIResponseCondenser` | `lib/services/ai_response_condenser.dart` |
| `AIResponseDetailMode` | `lib/models/ai_assistant.dart` |
| `FaultObservation`, `FaultInsight` | `lib/models/fault_insight.dart` |
| `DtcAnalysisContext` | `lib/models/dtc_analysis_context.dart` |

## Appearance and colours (2026-12-16)

| Component | Status | Notes |
|---|---|---|
| `AppearanceScreen` | New | `lib/screens/appearance_screen.dart`. Draft of mode and colours; the page is its own preview |
| `ThemePreviewCard` | New | Real components with sample values; ignores touch |
| `PaletteCard` | New | One palette, drawn in its own colours |
| `AppColorPicker` | New | `lib/widgets/app_color_picker.dart`. Shade area, hue slider, hex field; no package |
| `ColorDot` | New | Colour sample |
| `AskAssistantButton` | Modified | The label is always «اسأل AI»; `hint` (was `label`) describes the question for screen readers and long press |

## 3D car view (2026-12-16)

| Component | Status | Notes |
|---|---|---|
| `VehicleHeroImage` | Modified | `VehicleImageCard` with the name and buttons over it. The 3D car is in the «وضع القيادة» tab |
| `Vehicle3DModel`, `VehicleStage` | New | `lib/widgets/vehicle_3d/vehicle_3d_view.dart`. The car at one angle and colour; the studio background |
| `Vehicle3DPainter`, `VehiclePose` | New | `lib/widgets/vehicle_3d/vehicle_3d_painter.dart`. Projection and lighting on a normal `Canvas` |
| `VehicleMesh` | New | `lib/widgets/vehicle_3d/vehicle_mesh.dart`. Builds each body from its dimensions. To adjust a shape, edit its entry in `_shapes` |
| `VehicleImageBadge` | Modified | Was private (`_Badge`); shared by the photo and the model |

Saved in `SharedPreferences`: `vehicle_paint_v1` (colour per vehicle id).

## 3D Virtual Garage (2026-12-16)

| Component | Source | Notes |
|---|---|---|
| `VirtualGarageScreen` | `lib/screens/virtual_garage_screen.dart` | «وضع القيادة», a tab in `MainShell` (`embedded: true`) |
| `_Header` | same | Logo, name, model, match chip, live strip, notices |
| `_MatchChip`, `_MatchDetails` | same | «شكل تقريبي» and its explanation, accept and refuse |
| `_PhaseOverlay` | same | Preparing, approval, failure, photo |
| `_Dock`, `_DockItem` | same | Bottom bar: الزوايا، التخصيص، المكان، التفاعل، الصحة |
| `GarageViewsPanel` | `lib/widgets/virtual_garage/garage_panels.dart` | Camera views, auto-rotate, free orbit |
| `GarageCustomizePanel` | same | Paint, wheels, glass, interior; undo, compare, restore, save |
| `GarageEnvironmentPanel` | same | Scene cards |
| `GarageInteractPanel` | same | Doors, lights, wheels, steering |
| `showActualAppearance` | same | «ألوان سيارتي الحقيقية» |
| `GarageHealthPanel`, `showGarageSystem` | `lib/widgets/virtual_garage/garage_health_panel.dart` | Systems list and one system's details |
| `GarageLiveStrip` | same | Existing live readings |
| `GarageGlass`, `GarageRoundButton`, `GarageChoice`, `GarageLabel`, `ColorSwatchButton`, `GarageColorRow` | `lib/widgets/virtual_garage/garage_controls.dart` | Shared controls |
| `GarageStrings` | `lib/widgets/virtual_garage/garage_strings.dart` | All Arabic and English text |
| `GarageEngine`, `WebGarageEngine` | `lib/widgets/virtual_garage/garage_engine.dart` | The 3D view |
| `Vehicle3DStage` | `lib/widgets/vehicle_3d/vehicle_3d_stage.dart` | Built-in renderer: «أساسية» quality and fallback |
| `GarageMotionChip` | `lib/widgets/virtual_garage/garage_motion_panel.dart` | «تتحرك الآن»، «المحرك يعمل»، «متوقفة»، «لا بيانات حية» |
| `GarageDriveCluster` | same | **Modified 2026-12-20**: the «شريط العدادات» (instrument rail); see the section below |
| `showGarageSettings` | same | «إعدادات المرآب»: live motion, what the car sends, quality |
| `GarageBodyStrip`, `bodySignalIcon` | `lib/widgets/virtual_garage/garage_body_strip.dart` | Badges for what is open or lit in the real car |
| `BodySignalsScreen`, `_SignalTile`, `_LearnSheet` | `lib/screens/body_signals_screen.dart` | «أبواب سيارتي وأضواؤها»: state, setup in three steps, reason when unavailable |

Saved in `SharedPreferences`: `body_signals_v1` (learned bits per vehicle).

## Driving Mode redesign and CarImagesAPI (2026-12-20)

From `DRIVING_MODE_3D_REDESIGN_CARIMAGES_API.md`. The owner chose the «شريط العدادات» (instrument rail) layout on 2026-12-20. Full details: `DRIVING_MODE_3D_REDESIGN_IMPLEMENTATION_REPORT.md`.

| Component | Status | Source | Notes |
|---|---|---|---|
| `GarageDriveCluster` | Modified | `lib/widgets/virtual_garage/garage_motion_panel.dart` | Rail while driving: speed and RPM `LiveGauge`s, `GarageReadouts`, `GarageLinkState`, camera button, full-screen button. Scrolls on short screens |
| `GarageReadouts` | New | same | Coolant, battery, fuel (thresholds from `activeVehicleThresholds`), trip distance and trip time (`tripLog.activeTrip`). 5 per row, 3 below 340 px |
| `GarageReadout`, `GarageReadoutLevel` | New | same | One compact reading. «—» when not reported, clock icon when stale, warning/alarm colours from `Palette` |
| `GarageLinkState` | New | same | Dot and text: «بيانات حية» / «القراءات متأخرة» / «البيانات الحية غير متاحة». Live region for screen readers |
| `GarageDriveHud` | New | same | Speed and data state over the scene in full screen while driving |
| `showGarageCameraSheet` | New | same | Driving camera picker (10 angles + cinematic). Keys `drive-cameras`, `drive-<camera>`, `drive-cinematic`. Changing angle never reloads the model |
| `showGarageSettings` → «المجسّم أثناء القيادة» | Modified | same | `GarageDrivingModel` choice. Keys `driving-model-matched`, `driving-model-animated` |
| `GarageProviderPhoto` | New | `lib/widgets/virtual_garage/garage_provider_photo.dart` | Provider 2D photo: preview while the model loads, fallback before the user's saved photo. Says «صورة من المزوّد، ليست مجسّماً» |
| `_MatchDetails` | Modified | `lib/screens/virtual_garage_screen.dart` | Provider name and generation, watermark note, one-piece note, catalog issue, nearest-colour photo toggle (`garage-preview-paint`) |
| `_layout` (full screen, rail inset) | Modified | same | Full screen allowed while driving (keeps `GarageDriveHud`); rail inset 262 px; dock shrinks on short screens |
| `_scene` | Modified | same | Provider photo under the loading progress and in the photo phase |
| `GarageDriveCamera` | Modified | `lib/models/garage_model.dart` | Added `rightSide`, `front`, `rear`, `low`, `top`; stored names unchanged |
| `GarageStrings` | Modified | `lib/widgets/virtual_garage/garage_strings.dart` | Rail, provider, catalog, failure, colour and camera text in Arabic and English |
| Engine `low` view, speed lens | New | `tool/virtual_garage/engine/src/camera.js`, `main.js` | Low-angle camera; lens widens up to 4° with the real speed (effects only) |
| Engine `normalizeProviderModel` | New | `tool/virtual_garage/engine/src/materials.js` | Shading fix for provider files; texture and watermark untouched |
| Scene `drive_minimal` | New | `assets/virtual_garage/environments.json` | «طريق بسيط»: graphite road with studio light, no photo |

**«عرض سياراتي» test window (2026-12-21):**

| Component | Status | Source | Notes |
|---|---|---|---|
| `MyCarsViewerScreen` | New | `lib/screens/my_cars_viewer_screen.dart` | Tool «عرض سياراتي» (`my_cars_viewer`). Server catalog only. Car chips (`my-car:<id>`), run button (`my-cars-run`), 4:3 viewer, outcome line, step cards, copy report (`my-cars-copy`) |
| `MyCarEntry` | New | same | Current vehicle plus loaded fleet vehicles, as catalog queries |
| `_StepCard` | New | same | One step: state icon and label; when failed: title (`my-cars-issue:<reason>`), meaning, fix with owner, records, technical details (LTR, selectable) |
| `GarageProbeStrings` | New | `lib/widgets/virtual_garage/garage_probe_strings.dart` | Text for 33 reasons and 11 record problems, Arabic and English |

Non-UI parts (for reference): `GarageCatalogProbe` (`lib/controllers/garage_catalog_probe.dart`), `GarageRecordProblem`, `GarageModelProvider`, `GarageProviderPaint`, `GarageCatalogIssue`, `GarageDrivingModel` (`lib/models/garage_model.dart`); `GarageModelCache.stored`, `GarageModelLibrary.animatedFor`, `GarageModelRemote.issueOf` (`lib/data/garage_model_library.dart`); `GarageController.shownModel`, `.providerPreview`, `.typicalLength` (`lib/controllers/garage_controller.dart`).

## Accounts and sign-in (2026-12-17)

Sign-in is mandatory since 2026-12-17: `AccountGate` shows it before the app. `AUTH_REQUIRED=false` makes it optional. The account page opens from Settings → account card.

| Component | Source | Notes |
|---|---|---|
| `AccountGate` | `lib/screens/auth/account_gate.dart` | Chooses sign-in, code, first password or the app. Asks whether to move the phone's data into the account |
| `AuthFlowScreen` | `lib/screens/auth/auth_flow_screen.dart` | Holds the sign-in steps and their transitions |
| `LoginScreen` | same | Username, password, keep me signed in |
| `RegistrationScreen` | same | Username, email, phone, password, terms |
| `OtpVerificationScreen`, `OtpPanel` | same | Six-digit code, countdown, resend, change email |
| `PasswordRecoveryScreen`, `ResetPasswordScreen` | same | Forgotten password |
| `FirstPasswordScreen`, `NewPasswordForm` | same | Replaces a temporary password |
| `AccountEntryCard` | `lib/screens/auth/account_screen.dart` | Card in `SettingsScreen` |
| `AccountScreen` | same | Profile, phone, password, sessions, sign out |
| `ChangePasswordScreen` | same | |
| `SessionManagementScreen` | same | Signed-in devices |
| `TermsScreen` | `lib/screens/auth/terms_screen.dart` | **Draft text**, needs the owner's approval |
| `AuthScaffold`, `SubmitButton`, `FormMessage` | `lib/widgets/auth/auth_form.dart` | Page frame, button with progress, message above the form |
| `CredentialField`, `PasswordField`, `PhoneField`, `OtpCodeField` | same | Inputs. The phone field has the country code |
| `PasswordStrengthMeter` | same | Text and bar |
| `ServerWakeNotice` | `lib/widgets/auth/auth_form.dart` | «جارٍ الاتصال بالخادم…» while the server wakes |
| `SignInNotice` | `lib/widgets/auth/vehicle_claim_notice.dart` | Home: why nothing syncs without an account |
| `VehicleClaimNotice` | same | Home: state of linking an older car to the account |
| `_DeviceDataDialog` | `lib/screens/auth/account_gate.dart` | Choice of the phone's cars by name |
| `AuthStrings` | `lib/widgets/auth/auth_strings.dart` | All Arabic and English text |

## Fleet (2026-12-17)

Opened from Tools → «الأسطول». Everything shown comes from the server, which does not offer it yet.

| Component | Source | Notes |
|---|---|---|
| `FleetHomeScreen`, `FleetDashboardScreen` | `lib/screens/fleet/fleet_home_screen.dart` | Entry and dashboard |
| `FleetOverviewCard` | same | Totals. Missing numbers show «لا بيانات» |
| `FleetVehiclesScreen` | `lib/screens/fleet/fleet_vehicles_screen.dart` | Search, state filter, add a car |
| `openFleetVehicle`, `pickFleetVehicles` | same | Opens a car in the existing screens; chooses several cars |
| `FleetFormScreen` | `lib/screens/fleet/fleet_form_screen.dart` | Create and edit a fleet |
| `FleetMembersScreen`, `FleetMemberCard` | `lib/screens/fleet/fleet_members_screen.dart` | Users |
| `DriverAccountScreen` | same | Create a user |
| `FleetPermissionsScreen`, `FleetAccessEditor` | same | Role, permissions, cars |
| `showTemporaryCredentials`, `confirmSensitivePermissions` | same | Password shown once; confirmation |
| `VehicleAssignmentScreen` | `lib/screens/fleet/vehicle_assignment_screen.dart` | Current and past assignments |
| `FleetMapScreen` | `lib/screens/fleet/fleet_map_screen.dart` | Live, last known, stale, missing |
| `FleetAlertsScreen` | `lib/screens/fleet/fleet_alerts_screen.dart` | Uses `buildNotificationCard` |
| `FleetReportsScreen` | `lib/screens/fleet/fleet_reports_screen.dart` | Periods, comparisons, PDF |
| `FleetSettingsScreen`, `FleetAuditScreen` | `lib/screens/fleet/fleet_settings_screen.dart` | Location consent, log |
| `FleetVehicleSwitcher` | `lib/widgets/fleet/fleet_vehicle_switcher.dart` | Quick switch, also from Home |
| `FleetVehicleCard`, `FleetStateBadge` | `lib/widgets/fleet/fleet_widgets.dart` | Car row; state with icon and text |
| `FleetLoadView`, `FleetNotice`, `FleetSearchField` | same | Loading, empty, error, search |
| `ViewOnlyNotice` | same | Home notice: the device is not assumed to be in this car |
| `PermissionGate` | same | Explains a missing permission instead of the screen |
| `FleetStrings` | `lib/widgets/fleet/fleet_strings.dart` | All Arabic and English text |

Existing components changed: `HomeScreen` (switcher, view-only notice), `appTools` (tool «الأسطول», permission per tool), `MainShell` (`PermissionGate`), `SettingsScreen` (account card), `VehicleAssistantScreen` (fleet scope), `VehicleImageCard` (`compact`), `buildNotificationCard` (was inside the notifications screen).
