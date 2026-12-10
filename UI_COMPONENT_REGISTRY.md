# UI Component Registry — DriveScope

This file is the reference for asking for UI changes by name, for example "Modify `VehicleOverviewCarousel`" or "Change the animation of `VehicleOverviewPageIndicator`". Every name below is a real Dart class, function or widget key in the code, so it can be found with a search.

Keep this file up to date whenever one of these components is added, renamed or changed.

Status values used below:
- **New**: added in the task named.
- **Modified**: an existing component that changed.
- **Reused**: an existing component used as is.

Last updated: 2026-12-10 (`HOME_SCREEN_VEHICLE_OVERVIEW_CAROUSEL.md`, on top of `HOME_SCREEN_HERO_CARD_REDESIGN.md`).

---

## Home screen map

The owner chose not to capture screenshots for this task, so this numbered diagram replaces the annotated screenshot. Numbers match the sections below. Arabic is the default (right to left); English mirrors left/right.

```
┌──────────────────────────────────────────────┐
│ ⑳ HomeNotificationBell   ⑲ HomeConnectionBadge   DriveScope │  ← AppBar
├──────────────────────────────────────────────┤
│ ⑱ Welcome card (_DashboardHero)  — only while not connected  │
│    [ home-connect-button ]   [ إدارة الأجهزة ]               │
├──────────────────────────────────────────────┤
│ ⑰ HomeVehicleCard (full-bleed hero)                          │
│   ┌ hero image ───────────────────────────────┐              │
│   │ ✎ ⇄ (_HeroAction ×2)        badge         │              │
│   │                         nickname / make   │              │
│   └───────────────────────────────────────────┘              │
│   year │ odometer  ·  VIN (copy)  ·  specs  ·  history ×2    │
├──────────────────────────────────────────────┤
│ ① VehicleOverviewCarousel  (swipe ← →)                       │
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
│   ② VehicleOverviewPageIndicator  ● ━━ ●                     │
├──────────────────────────────────────────────┤
│ ⑭ ToolsHub (الأدوات)                                         │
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
- **Arabic / English:** مؤشر صفحات الدوّار / Carousel page indicator
- **Status:** New
- **Location / parent:** Below the pages. Parent: `VehicleOverviewCarousel`.
- **Responsibility:** One pill per page. The active pill widens (8 → 26 pt) and its color blends from the border color to the primary color, driven by the swipe position itself.
  - Each pill is a 44 pt button labelled "Page n of 3: name".
  - Keys: `carousel-indicator-0` … `carousel-indicator-2`.
- **Actions:** Tap → `animateToPage` (300 ms, `AppMotion.move`), or `jumpToPage` under Reduced Motion.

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

### ⑭ `ToolsHub`
- **Arabic / English:** الأدوات / Tools
- **Status:** Reused (unchanged)
- **Source:** `lib/screens/home_widgets/vehicle_overview.dart`
- **Responsibility:** Quick-access grid. «الفحص الشامل» (comprehensive scan) stays here by the owner's choice.

### ⑰ `HomeVehicleCard`
- **Arabic / English:** بطاقة المركبة / Vehicle card
- **Status:** Modified in the hero-card task
- **Source:** `lib/screens/home_widgets/vehicle_card.dart`
- **Responsibility:** Full-bleed photo with nickname and make/model, switch-vehicle and edit-photo buttons (`_HeroAction`, keys `hero-switch-vehicle` and `hero-edit-image`), year and odometer, VIN with copy, specs, Health and Diagnostic history buttons.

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
