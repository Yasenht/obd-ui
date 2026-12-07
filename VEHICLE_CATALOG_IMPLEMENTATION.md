# Vehicle Catalog Expansion — Implementation

**Date:** 2026-12-07
**Requirements:** `VEHICLE_CATALOG_EXPANSION_REQUIREMENTS.md`
**Backend contract:** `VEHICLE_CATALOG_BACKEND_REQUIREMENTS.md`
**Tests:** `TEST_REPORT.md` Part 8 (§43–§48)

## 1. Starting point (analysis)

| Area | Before | Problem |
|---|---|---|
| Catalog | `VehicleCatalog`: a hard-coded `const` list of 23 makes and 192 models, with no years, generations or engines | Small, US/Japan-centric; no Chinese, French, Italian or British brands; no specifications |
| Registration UI | `_VehicleRegistrationForm` in `home_screen.dart`: VIN, name, make/model/year pickers, odometer | `_save` **rejected** any make or model not in the lists, so many cars could not be registered |
| VIN | `VehicleVin` checked the format; `readVinForRegistration` read it from the device | No decoding |
| Logos | `VehicleLogoService`: car-logos-dataset v2.8.0 via jsDelivr, cached | Name-derived slug only (GAC, BAIC and Range Rover had no logo) |
| Images | `VehicleImageService`: Wikimedia Commons search, first hit | An unrelated car could be shown as the vehicle; in-memory cache only |
| Backend | `POST /api/vehicles/` takes `vin`, `vehicle_name`, `make`, `model`, `year` | No place for extended specs |
| Diagnostics | Gated by registered vehicle and VIN; the legacy local year selection blocked OBD for ≤ 2005 | — |

Nothing above was deleted:
- the legacy lists stay in `VehicleCatalog` as the **seed** and are merged into the full catalog;
- the local year rule (`minSupportedYear`, `vehicleUnsupported`) is unchanged;
- every existing API, model field and test behaviour is kept, except that the Commons title check is now stricter (see §7).

## 2. Data sources (evaluation and choice)

All sources were checked on 2026-12-07 with live requests from this machine.

| Source | Coverage | Legacy | EU / Asia / US / MENA | Accuracy | API, limits | Terms | Offline | Decision |
|---|---|---|---|---|---|---|---|---|
| **Curated catalog** (`tool/vehicle_catalog/source/*.vdsl`, this project) | Global, focused on brands sold in Libya, North Africa and the GCC | 1960s–today | All | Hand-curated; values omitted when uncertain; build-time validation | None needed | Project-owned | **Yes (bundled)** | **Primary** for manufacturers, models, generations, trims and engines |
| **NHTSA vPIC** (`vpic.nhtsa.dot.gov`) | Vehicles sold in North America | 1981+ | US: excellent. Others: **make and year only** (an EU VW VIN `WVWZZZ1JZ3W386752` decoded to "VOLKSWAGEN, 2003, no model"). Chery WMI `LVV`: no result. `GetModelsForMake/chery`: 0; `geely`: scooter junk; `peugeot`: 8 old US imports | Authoritative for NA VINs (Honda `1HGCM82633A004352` → Accord EX-V6, J30A4, 3.0 L) | Free, no key, JSON; no published fixed limit (reasonable use) | US government, public domain | Downloadable SQL dump only | **Secondary:** VIN decoding (automatic for NA VINs, on request otherwise); NA model lists on request |
| **car-logos-dataset** v2.8.0 (filippofilip95, MIT) | 435 brands, many Chinese ones (`gac-group`, `baic-motor`, `jetour`, `exeed`, `tank`...) | — | All | Good | jsDelivr CDN, no key | MIT (logos are trademarks of their owners, shown to identify the maker) | Slug index committed (`logo_slugs_v2.8.0.txt`) | **Kept** (already integrated); catalog maps each brand to a verified slug |
| **Wikimedia Commons** | Images of most models | Yes | All | Variable, so results are now validated | MediaWiki API, no key | Per-file CC licences (attribution shown) | No | **Kept** (already integrated), made stricter |
| CarQuery API | Trims with specs | ~1941–2022 | Global but stale | Mixed | JSONP over plain HTTP | Non-commercial restrictions | Paid dump | **Rejected**: unreachable during evaluation (connection failed); stale; terms |
| open-vehicle-db (GitHub) | US make/model/year | Yes | US only | Derived from US sources | Static JSON | **No licence declared**, so it cannot be redistributed | Yes | **Rejected** (licence) |
| FuelEconomy.gov | US models 1984+ with engine, transmission and drive | Yes | US only | Good for US | Free REST | Public domain | XML/CSV dumps | **Not integrated**: duplicates NHTSA's US coverage; a candidate for a later US engine enrichment |
| Wikidata | Many models with production years | Partial | All | Inconsistent structure | SPARQL with rate limits | CC0 | Dumps | **Not integrated**: too inconsistent for generations and engines without heavy cleaning |
| CarAPI / Auto-Data / Teoalida | Rich | Yes | Mostly global | Good | Paid / keyed | Commercial licences | Paid | **Rejected** (not free, cannot redistribute) |

**Conclusion.** No single free source covers MENA. Chinese brands are missing from NHTSA, and GCC-spec engines are absent everywhere. So the design combines several sources behind one service, `VehicleCatalog`:
- the curated offline catalog;
- the legacy seed;
- NHTSA for VIN decoding and US model lists;
- car-logos-dataset for logos;
- Commons for images.

### 2.1 Coverage limitations (honest)

- **Years are model years and approximate.** Market launch dates differ by country. The UI says so, and a year outside the listed range can always be chosen ("show all years").
- **Engines and trims are partial.** They are detailed for the brands common in Libya and the GCC; niche brands often have models only. Authors were told to **omit rather than guess** engine codes, power and trims. Each source file's author report lists what was left out on purpose (see §6).
- **The curated data was written by AI-assisted authoring and has not been checked against manufacturer documents.** The build validates structure (codes, years, duplicates, logos), not real-world truth. Treat it as a reviewed draft and correct it through the `.vdsl` files.
- **WMI table:** 280 entries; only codes we are confident about. Unknown WMIs give no manufacturer suggestion, and the user picks one manually. Shared group WMIs (FCA `1C4`, GM Holden `6G1`, Great Wall `LGW`, FAW-VW `LFV`...) list every candidate brand and the UI asks.
- **Model year from the VIN** is only reliable for North-American VINs, or when NHTSA confirms it. Elsewhere position 10 may not encode the year at all, so it is shown as "تقديرية" (estimated) and never auto-filled.
- **NHTSA** knows North-American-market vehicles only. GCC-, Korean- and European-spec cars usually decode to make and year only.

## 3. Architecture

```
assets/vehicle_catalog/catalog.json  ← tool/vehicle_catalog/build_catalog.dart ← source/*.vdsl (+ wmi.vdsl, logo_slugs_v2.8.0.txt)
        │
        ▼
VehicleCatalog (lib/services/vehicle_catalog.dart)   ← the existing service, extended (no duplicate service)
  • static legacy API kept: makes, modelsByMake, modelsFor, years, minSupportedYear, isYearSupported
  • load(): asset → isolate parse (>256 KB) → merge legacy seed → ChangeNotifier
  • dataOrSeed (UI never waits; falls back to the seed if the asset fails)
  • resolveManufacturer / resolveModel (aliases, Arabic names, make-prefixed names)
  • popular() (Libya rank), frequentManufacturerIds() / recordManufacturerSelection()
  • yearsFor(), enginesFor(), logoSlugFor(), matchesQuery()
  • onlineModels() → NHTSA GetModelsForMakeYear (car+truck+mpv), cached 30 days
        │
        ├── VinDecoder (lib/services/vin_decoder.dart)
        │     decodeOffline(): WMI (catalog), plant country, ISO 3779 check digit, model year (pos 10, NA rule pos 7)
        │     decode(): + NHTSA DecodeVinValues (cached 180 d / misses 7 d), merge(): normalises make, resolves group WMIs
        │
        ├── VehicleLogoService (existing) + logoForSlug() — slug supplied by the catalog
        └── VehicleImageService (existing) — title validation, exactMatch flag, generation-aware query, persistent cache

Models: lib/models/vehicle_catalog_data.dart (CatalogManufacturer/Model/Generation/Engine/Wmi, enums, catalogSearchKey)
        lib/models/vehicle_specs.dart (VehicleSpecs, VinDecodeResult)
Persistence: lib/data/vehicle_spec_store.dart (SharedPreferences `vehicle_specs_v1`)
Sync: outbox kind `vehicleSpecs` → VehicleDetailsRepository.pushSpecs → PUT /api/vehicles/:id/specs/ (VehicleSpecsRemote)
UI: lib/widgets/vehicle_picker.dart (rich searchable sheet), lib/widgets/vehicle_spec_form.dart (steps 1–7 + VehicleSpecDraft),
    home_screen.dart _VehicleRegistrationForm (steps 8–9), home_widgets/vehicle_specs_editor.dart, vehicle_card.dart
```

`AppController` owns `vehicleCatalog`, `vinDecoder` and `vehicleSpecStore`. They default to the shared instances and can be injected in tests, so widgets get them through `context.controller`. The UI holds no catalog data.

### 3.1 Normalisation and duplicate prevention

`catalogSearchKey()` is used by the build tool, the service, search and the tests. It:
- lowercases;
- folds Latin diacritics (`Škoda` → `skoda`, `Citroën` → `citroen`);
- maps `&` → `and`;
- removes Arabic diacritics and tatweel;
- unifies أ/إ/آ → ا, ة → ه, ى → ي, ؤ → و, ئ → ي;
- maps Arabic-Indic digits to 0–9;
- removes every other symbol and space.

**Build time:**
- a make name or alias that maps to two manufacturers is an **error**;
- so is a model name or alias that maps to two models of the same make.

**Run time:**
- typed manual names are cleaned (`cleanVehicleName`: whitespace, control characters, at most 40 characters) and then **matched to the catalog first**. "vw" becomes Volkswagen and "مرسيدس" becomes Mercedes-Benz, with a confirmation snackbar, so no duplicate brand is created.
- Legacy spellings resolve through aliases: `Ram` → RAM, `Series 3` → 3 Series, `Mazda 3` → Mazda3 / Mazda 3.
- Stored records are **never rewritten**.

### 3.2 Catalog build pipeline

- **Source format:** `tool/vehicle_catalog/README.md`, a line-based `.vdsl` with `make`, `model`, `gen`, `eng` and `wmi` records.
- **Command:** `dart run tool/vehicle_catalog/build_catalog.dart`. It validates and then writes the asset; `--check <file>` only validates.
- **Errors (block the build):**
  - unknown codes;
  - bad years;
  - duplicate ids, names or aliases;
  - logo slugs not in the pinned dataset;
  - WMI entries that point to unknown makes;
  - missing Arabic names.
- **Warnings (printed only):** a model's years outside its brand's years, a generation's years outside its model's, and overlapping generations.
- **Ids are deterministic slugs:** `make`, `make/model`, `make/model/gen`, `…/litres-fuel-code-power`.

## 4. Vehicle selection workflow (UI)

Open it with "اختيار أو إضافة مركبة" (select or add vehicle), then "إضافة مركبة جديدة" (add new vehicle). Every step shows a numbered badge that turns into a ✓ when done.

| Step | UI | Behaviour |
|---|---|---|
| shortcut | "لديك رقم الهيكل؟ املأ البيانات تلقائياً" (have the VIN? fill the data automatically) | Scrolls to step 8 and focuses the VIN field |
| 1 Manufacturer | Searchable sheet: **Frequently selected** (this device), **Popular in Libya** (catalog rank), **All A–Z**. Logo, Arabic name, country and model count on each row. | Search matches Latin names, Arabic names and aliases ("فولكس", "vw"). "Not listed? Enter it" → manual name (normalised, matched to the catalog first). |
| 2 Model | Models of that manufacturer only, A–Z, with production years and body types. "More models from NHTSA (US imports)" for NA-relevant brands. | Manual entry allowed. A typed name is matched to the catalog through aliases. |
| 3 Year | The model's production range (to next model year). "Year missing? Show all years". | The generic note is kept for manual models. Changing the make resets the model and year, as before. |
| 4 Generation & trim | Chips of the generations matching the year (auto-selected when there is only one), catalog trims, and "Other…" for typed values. | Optional. |
| 5 Engine | Engine options for the generation (or the model), with fuel, transmissions, drive and market. "Not sure" and "Enter manually…" (litres + code; Arabic digits and comma accepted). | Auto-selected **only when there is exactly one** option. |
| 6 Fuel | Petrol, diesel, hybrid, PHEV, EV, and "More…" (MHEV, EREV, LPG, CNG, hydrogen, flex). | Filled from the engine and editable. |
| 7 Transmission | The engine's transmissions first, then "Other…". | Single-speed is pre-filled for EVs. |
| extras | Body type, drive type, market spec (GCC, US, EU, KR, JP, CN, MENA) | Optional |
| 8 VIN | The existing field and "read VIN from device" button, a **decode card**, then name (defaults to "Make Model") and odometer (unchanged) | See §5 |
| 9 Confirm | Logo, "Make Model Year", specs summary, name and VIN, plus notices | Notices: OBD support is detected by Freematics, not assumed from the model; year < 2006 may lack OBD-II; EVs have limited standard OBD data; manual make/model saved as typed |

**Status and errors:**
- A static (not animated) note shows while the full catalog loads; the seed list is usable immediately.
- If the asset fails to load, a note says so and manual entry remains available.
- An NHTSA failure shows an explicit note, and the offline result stays.

**Presentation:** RTL Arabic by default, with English strings when the locale is `en`. Latin brand and model names render LTR inside the RTL layout. The app's palette is used, so light and dark modes both work. Animations go through `AppMotion`/`MotionEntrance`/`AnimatedSize`, which respect reduce-motion.

**Never blocked:**
- Registration needs only make, model and year (from the catalog **or typed**) plus a valid 17-character VIN; the VIN is required by the existing backend.
- An unknown vehicle or a failed decode never prevents saving.
- The vehicle name defaults to "Make Model" if left empty.

## 5. VIN decoding

1. When the field reaches 17 valid characters (typed or read from the device), it is decoded **offline** at once. This gives the WMI make, plant country, check digit and the model-year candidates.
2. **North-American VINs** (first character 1–5) are then sent to NHTSA automatically. For other VINs a "بحث مفصّل عبر NHTSA" (detailed NHTSA lookup) button appears, with a note that only the VIN is sent.
3. **Filling rules:**
   - Decoded values fill **empty fields only**; the user's choices are never replaced silently.
   - "تطبيق على الحقول" (apply to fields) overwrites deliberately, including an estimated year.
   - Filled fields carry a "من رقم الهيكل" (from VIN) badge, which disappears when the user edits the field.
4. **Resolution:**
   - **Group WMIs** show the candidate brands as chips.
   - **Sub-brands** are resolved: a Land Rover VIN with the model "Range Rover Sport" switches to the Range Rover brand.
   - **NHTSA engines** are matched to catalog engines by code, then by displacement and fuel, and kept as manual values when ambiguous.

## 6. Catalog content

Build of 2026-12-07: **0 errors, 0 warnings.**

| Total | Count |
|---|---|
| Manufacturers | **157** (62 flagged as common in Libya / MENA; 150 with a verified logo slug) |
| Models | **1,938** (oldest nameplate 1935) |
| Generations | **2,015** (744 models have generations; 628 generations list trims) |
| Engine / powertrain options | **8,790**:<br>• combustion: petrol 5,914, diesel 1,700, LPG 37, CNG 31, flex 7<br>• electrified: EV 413, hybrid 219, PHEV 219, MHEV 217, EREV 28<br>• hydrogen fuel cell 5 |
| VIN WMI codes | **280** |
| Brand countries | CN 58, US 21, JP 16, GB 10, IT 8, DE 7, FR 6, KR 6, IN 5, RU 4, SE 3, plus ES, IR, MY, RO, AU, TW, TR, VN, UA, CZ |

| Source file | Brands | Models | Generations | Engines |
|---|---|---|---|---|
| `japan.vdsl`: Toyota, Lexus, Nissan, Infiniti, Datsun, Honda, Acura, Mazda, Mitsubishi, Suzuki, Subaru, Isuzu, Daihatsu, Hino, Scion, Mitsuoka | 16 | 291 | 597 | 1,450 |
| `korea_asia_other.vdsl`: Hyundai, Kia, Genesis, KGM (SsangYong), Daewoo, Renault Korea, Tata, Mahindra, Maruti Suzuki, Hindustan, Force, Proton, Perodua, VinFast, Togg, Saipa, Iran Khodro, Holden, Luxgen, Lada, UAZ, GAZ, Moskvich, ZAZ | 24 | 289 | 252 | 1,122 |
| `europe.vdsl`: Volkswagen, Mercedes-Benz, BMW, Audi, Opel, Škoda, Porsche, MINI, Smart, SEAT, CUPRA, Volvo, Polestar, Saab | 14 | 279 | 412 | 2,373 |
| `usa.vdsl`: Chevrolet, Ford, GMC, Jeep, Dodge, RAM, Chrysler, Cadillac, Lincoln, Buick, Tesla, Hummer, Pontiac, Mercury, Saturn, Plymouth, Oldsmobile, Rivian, Lucid, Geo, Eagle | 21 | 327 | 325 | 1,329 |
| `france.vdsl`: Peugeot, Renault, Citroën, DS Automobiles, Dacia, Alpine, Bugatti | 7 | 168 | 149 | 1,094 |
| `uk_italy.vdsl`: Land Rover, Range Rover, Jaguar, Bentley, Rolls-Royce, MG, Aston Martin, McLaren, Lotus, Fiat, Abarth, Alfa Romeo, Ferrari, Maserati, Lamborghini, Lancia, Iveco | 17 | 269 | 208 | 989 |
| `china.vdsl`: Chery, Geely, BYD, Haval, Great Wall, Changan, JAC, GAC, Jetour, Dongfeng, BAIC, Hongqi, Tank, Exeed, Omoda, Jaecoo, FAW, Bestune, JMC, Foton, Kaiyi, Soueast, Zotye, Lifan, Brilliance, Haima, Zeekr, Lynk & Co, NIO, XPeng, Li Auto, Leapmotor, Neta, Deepal, Avatr, AITO, Denza, ORA, WEY, Wuling, Baojun, Maxus, Jetta, Geometry, Livan, Voyah, Forthing, DFSK, Aion, Fangchengbao, Yangwang, Xiaomi, iCAR, Rox, Riddara, King Long, Higer, Yutong | 58 | 315 | 72 | 433 |
| `wmi.vdsl` | — | — | — | 280 WMI |

**Depth for the most common brands in Libya** (models / generations / engines):

| Brand | M / G / E | Brand | M / G / E | Brand | M / G / E |
|---|---|---|---|---|---|
| Toyota | 59 / 158 / 406 | Chevrolet | 53 / 92 / 287 | Peugeot | 43 / 38 / 329 |
| Hyundai | 53 / 86 / 367 | Volkswagen | 39 / 69 / 423 | Renault | 50 / 65 / 361 |
| Kia | 37 / 60 / 271 | Mercedes-Benz | 44 / 80 / 534 | BMW | 36 / 81 / 361 |
| Nissan | 36 / 110 / 227 | Ford | 42 / 85 / 288 | Opel | 33 / 50 / 252 |
| Mitsubishi | 19 / 39 / 107 | Fiat | 47 / 54 / 260 | Audi | 25 / 48 / 283 |
| Chery | 18 / 10 / 41 | Geely | 19 / 10 / 30 | Changan | 13 / 11 / 26 |

### 6.1 How the content was produced

The sources were written in parallel, one region per author pass, using AI-assisted authoring under the `README.md` accuracy rules:
- omit rather than guess;
- never invent a model or generation;
- prefer GCC / MENA variants.

Each pass validated its file with `--check`, and the combined build validates them together. The France pass reports using targeted web searches for about ten uncertain facts; the other passes relied on recall and omitted what they were unsure of.

The **main deliberate gaps** reported by the authors were:
- **Chinese brands:** still the thinnest region relative to its importance in Libya. A follow-up pass added generations, Gulf (GCC) trims on 40 generations, and new models such as the Jetour T1 and GAC GS3 Emzoom. It also updated engines, for example the 2.0T Geely Okavango sold in the Gulf since 2024. BYD and Great Wall are still mostly model level. Engine codes appear only where confident (Chery SQR*, Geely JLH*, GWM GW4*).
- **Power figures** are mostly omitted. Where given, they are a single representative value (PS for most European and Italian engines).
- **Engine codes** are omitted where a code changed mid-generation (GM Duramax, Hyundai Smartstream) or where an engine was sourced from another maker:
  - Ford engines in the Amarok and Transporter;
  - Mitsubishi engines in Peugeot and Citroën SUVs;
  - Nissan engines in Renault models;
  - BMW engines in the Range Rover.
- **Market-specific uncertainty:**
  - the 2004–2011 Middle-East Nissan Sunny generation is not listed;
  - some GCC trims are absent;
  - open-ended years (still in production) and some end years are best estimates for a handful of models, for example Peugeot 301 / C-Elysée end 2023, Tesla Model S/X end 2026, and Jaguar F-Pace still in production.
- **Format limits:**
  - one fuel per engine, so diesel mild hybrids are `mhev`;
  - displacement has one decimal (6.75 L → 6.8);
  - EV two-speed gearboxes are coded `AT`.
- **Spellings:** `206+` is `206 Plus`, and `Doblò` is `Doblo` with an alias. The build now folds every Latin accent in ids.
- **Arabic transliteration collision:** GMC and JMC both had "جي ام سي". JMC now uses "جيه إم سي", and the build rejects any future duplicate.


## 7. Images and logos

**Logos:**
- Each catalog brand maps to a slug verified against the pinned dataset index (`gac-group`, `baic-motor`, `land-rover` for Range Rover...). Brands without a logo use the existing fallback icon.
- `VehicleBrandLogo` resolves the slug in this order: explicit slug → catalog → legacy name rule.
- At most 48 logos are persisted (was 24), so the picker's common brands do not churn.

**Images:**
- A Commons result is accepted only if its **file title names the manufacturer (or an alias) and the model**. Short names (ES, X5, 300) must match a whole token.
- `exactMatch` is set only when the title also names the model year (±1) or the generation code. Otherwise the card shows a "صورة توضيحية للطراز" (illustrative image of the model) badge, and the source dialog repeats the caveat.
- When it is known, the generation is added to the search.
- Lookups are cached for 30 days (misses for 3 days) on top of the existing in-memory cache.
- **Custom images are untouched**: the repository logic is unchanged, and custom images still take priority.

## 8. Integration with diagnostics and other features

| Feature | Change |
|---|---|
| Registration and backend | `POST /api/vehicles/` payload **unchanged**; specs are saved locally and queued (outbox `vehicleSpecs`) for `PUT /vehicles/:id/specs/`. The current server returns 404, so the item is deferred 24 h and never dropped. |
| Selected vehicle / restore / device association | `VehicleDetailsRecord.specs` is optional and old JSON loads unchanged. Specs come from the store on select and on restore. |
| BLE, protocol detection, ECU, DTC, live data, scanning, notifications, anomalies, baseline | **No change.** They key on the server id and VIN. Capability is still discovered from the vehicle through Freematics, and catalog data never enables or disables a system. The legacy year rule (`vehicleUnsupported`) still applies only to the legacy local selection, as before. |
| Health history / profile | The profile's make, model and year now come from the registered vehicle (previously only from the legacy local selection, so registered vehicles had empty values). |
| PDF report | A "مواصفات المركبة" (vehicle specifications) section (rows plus a note that systems are detected from the car); `specs` added to the supplemental "معلومات المركبة" (vehicle information) data. |
| AI assistant | The overview header shows the specs. The server-side assistant gets them once the backend stores them (requirement C4). |
| Maintenance | No change; it uses the vehicle id. |
| Vehicle card | A new "المواصفات" (specifications) tile opens the specs editor. That is how vehicles registered before this release get specs. |

## 9. Files

**New:**
- `lib/models/vehicle_catalog_data.dart`
- `lib/models/vehicle_specs.dart`
- `lib/services/vin_decoder.dart`
- `lib/data/vehicle_spec_store.dart`
- `lib/widgets/vehicle_spec_form.dart`
- `lib/screens/home_widgets/vehicle_specs_editor.dart`
- `tool/vehicle_catalog/` (README, build tool, logo index, sources)
- `assets/vehicle_catalog/catalog.json`
- tests: `vehicle_catalog_expansion_test`, `vin_decoder_test`, `vehicle_spec_registration_test`, `vehicle_selection_ui_test`, `support/vehicle_catalog_fixture`

**Changed:**
- `lib/services/vehicle_catalog.dart`
- `lib/services/vehicle_logo_service.dart`
- `lib/services/vehicle_image_service.dart`
- `lib/services/vehicle_management_api.dart`
- `lib/vehicle_details_repository.dart`
- `lib/models.dart`
- `lib/models/vehicle_management.dart`
- `lib/data/pending_submission_queue.dart` (one kind added)
- `lib/controllers/app_controller.dart`
- `lib/controllers/app_controller_assistant.dart`
- `lib/screens/home_screen.dart`
- `lib/screens/home_widgets/vehicle_card.dart`
- `lib/screens/vehicle_assistant_screen.dart`
- `lib/widgets/vehicle_picker.dart`
- `lib/widgets/vehicle_brand_logo.dart`
- `lib/widgets/vehicle_image_card.dart`
- `lib/main.dart`
- `pubspec.yaml` (asset folder only; **no new dependency**)
- `test/vehicle_image_service_test.dart`

**Firmware:** not touched.

## 10. Maintaining the catalog

1. Edit or add `.vdsl` lines. Follow the accuracy rules in `tool/vehicle_catalog/README.md`, and omit anything you are unsure of.
2. Run `dart run tool/vehicle_catalog/build_catalog.dart`. Fix all errors, and review the warnings.
3. Run `flutter test test/vehicle_catalog_expansion_test.dart`. It checks the required brands, legacy compatibility, unique ids and aliases, the logo slugs and the WMI targets.
4. Keep ids stable. Renaming a head changes the id, and stored specs keep the old id: harmless, but the engine or generation picker then falls back to manual values. Add the old name as an alias instead.
