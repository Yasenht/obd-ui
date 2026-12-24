# Theme customization

Implements `DYNAMIC_THEME_AND_COLOR_CUSTOMIZATION.md`. Added 2026-12-16.

The user opens **الإعدادات → المظهر والتخصيص** (Settings → Appearance & customization), picks a palette or their own colours, sees the result at once, and applies it. No restart, no server request, no firmware change, no new package.

The original DriveScope theme is the default and has not changed: every `ThemeData` property and every palette value was compared with the previous version and found identical.

## How it works

| Step | Where |
|---|---|
| The user's choice: a preset, or three colours (primary, secondary, accent) | `AppThemeSettings`, `AppThemeColors`, `AppThemePreset` in `lib/theme/app_theme_settings.dart` |
| Three colours → the full light or dark palette | `Palette.resolve`, `AppAccentColor.resolve` in `lib/theme/app_colors.dart` |
| Palette → `ThemeData` (built once per colour set, 8 kept) | `AppTheme.light([colors])`, `AppTheme.dark([colors])` in `lib/theme/app_theme.dart` |
| Save, restore, notify | `AppController.themeSettings`, `applyAppearance` |
| Apply to the whole app | `MaterialApp.theme` / `darkTheme` in `lib/main.dart` |

`Palette` and `AppAccentColor` are now `ThemeExtension`s carried by `ThemeData`. Screens still call `Palette.of(context)` and `AppAccentColor.of(context)` as before, so they follow the user's colours without edits, and theme changes animate.

### What each colour controls

| Colour | Used for |
|---|---|
| Primary | Icons, links, gauges, charts, input focus, outlined and text buttons |
| Secondary | A light tint on backgrounds, cards, borders and muted text |
| Accent | Filled buttons, selected tab, switches, checkboxes |

### Readability

- A colour is lightened or darkened only as far as needed: 4.5:1 for text and icons, 3:1 for switches and checkboxes.
- Backgrounds are tinted **without changing their brightness**, so text and status colours keep their original contrast.
- Button labels become white or dark, whichever is clearer.

### Safety colours

- Critical, warning, success, information and maintenance colours are fixed. No palette can change them.
- If a chosen colour is too close to the critical red, its hue is moved away from it (`ThemeColorMath.keepApart`). Crimson Red and a custom red therefore lean towards pink-red.
- Status is still shown with an icon and a word, not colour alone.

## Palettes

| `AppThemePreset` | Arabic | Primary | Secondary | Accent |
|---|---|---|---|---|
| `original` | DriveScope الأصلي | `#222831` | `#9CA3AF` | `#FFD369` |
| `electricBlue` | أزرق كهربائي | `#1D5FD1` | `#4F6F9F` | `#1F6FEB` |
| `emeraldGreen` | أخضر زمردي | `#0B7560` | `#4F8578` | `#06806A` |
| `midnightPurple` | بنفسجي ليلي | `#6542D8` | `#6A5F9E` | `#7450EE` |
| `sunsetOrange` | برتقالي الغروب | `#B6480C` | `#A07C68` | `#FF8A3D` |
| `titaniumGray` | رمادي تيتانيوم | `#4A5560` | `#87919B` | `#5B6876` |
| `crimsonRed` | أحمر قرمزي | `#A80F4E` | `#93707F` | `#C7175E` |
| `oceanTeal` | فيروزي بحري | `#0B6E83` | `#5B8A94` | `#0A7C92` |
| custom (no enum value) | ألواني | user | user | user |

Every palette works in light, dark and system mode.

### Adding a palette

Add one value to `AppThemePreset` with its Arabic name, English name and three colours. The screen, saving and the contrast tests read the same list. Run `flutter test test/theme_customization_test.dart`. Never rename a published value: its name is what is saved.

## Screen

`AppearanceScreen` is itself the preview: the whole page is drawn with the selected colours, while the rest of the app waits for «تطبيق المظهر».

| Component | File | Role |
|---|---|---|
| `AppearanceScreen` | `lib/screens/appearance_screen.dart` | The page, its draft state and the actions |
| `ThemePreviewCard` | same | Real gauge, chart, status chips, buttons and navigation bar with sample values, labelled as samples |
| `PaletteCard` | same | A palette as a small dashboard in its own colours; border and check mark when selected |
| `AppearanceStrings` | same | Arabic and English text |
| `AppColorPicker` | `lib/widgets/app_color_picker.dart` | Saturation/brightness area, hue slider, `#RRGGBB` field |
| `ColorDot` | same | Colour sample |

- **تطبيق المظهر**: applies and saves mode and colours together. Disabled when nothing changed.
- **إلغاء**: leaves without changes. The system back gesture asks first if there are unsaved changes.
- **استعادة الألوان الأصلية**: selects the original palette; it takes effect on Apply.
- Switching to a preset keeps the custom colours, so «ألواني» brings them back.
- Reduced motion turns the transitions off.

The three display-mode options in Settings are still there and still apply at once.

## Storage

`SharedPreferences`, key `app_theme_colors_v1`:

```json
{"id":"custom","custom":{"primary":"#123456","secondary":"#654321","accent":"#00AA88"}}
```

`id` is the preset name or `custom`. The key is removed when the original theme is applied and no custom colours exist. Missing, damaged or unknown values fall back to the original theme without an error. The mode stays in `app_theme_mode_v1`.

**Server:** there is no endpoint for interface preferences and no user account, so nothing is synced. No backend change is needed, so `THEME_CUSTOMIZATION_BACKEND_REQUIREMENTS.md` was not created.

## Files

**New:** `lib/theme/app_theme_settings.dart`, `lib/screens/appearance_screen.dart`, `lib/widgets/app_color_picker.dart`, `test/theme_customization_test.dart`.

**Changed:**

- Theme: `app_colors.dart`, `app_theme.dart`.
- State: `app_controller.dart`, `main.dart`, `settings_screen.dart` (new entry).
- Fixed brand colours replaced by the palette: `home_screen.dart` (welcome card), `common.dart` (tool icons), `faults_screen.dart` (freeze-frame icon).
- Nine copies of «grey in dark, green in light» replaced by `Palette.healthy`, same colours: `diagnostic_scanner_screen.dart`, `device_management_screen.dart`, `live_data_screen.dart`, `maintenance_center_screen.dart`, `vehicle_connection_card.dart`, `remote_health_score_card.dart`.

One visible difference in the original theme: the freeze-frame icon on the Faults page was almost invisible in dark mode (1.17:1) and is now readable.

## Testing

See `TEST_REPORT.md` Part 27.

## Known limitations

- Emerald Green is close to the fixed "healthy" green. Nothing is lost for safety, but a healthy status stands out less by colour; its icon and word remain.
- The start-up splash keeps the original DriveScope colours.
- Maps and car photos keep their own colours.
- Colours are saved on the phone only and are lost if the app is removed.
- The app is fixed to Arabic, so the English text is reachable only in tests.
