# driveScop vehicle catalog sources

The app ships an **offline** vehicle catalog (`assets/vehicle_catalog/catalog.json`).
It is generated from the human-readable source files in `source/*.vdsl` by:

```bash
dart run tool/vehicle_catalog/build_catalog.dart
```

Validate one file without writing the asset:

```bash
dart run tool/vehicle_catalog/build_catalog.dart --check tool/vehicle_catalog/source/japan.vdsl
```

The build fails (exit code 1, nothing written) on any **error**. **Warnings** are printed but do not block.

## File format (`.vdsl`)

- One record per line. Blank lines and lines starting with `#` are ignored.
- Leading spaces are only for readability (indent `model` under `make`, `gen` under `model`, `eng` under `gen`).
- A record is `<keyword> <head> | key=value | key=value ...`
- List values are comma-separated: `body=sedan,hatchback`.
- Never use `|` or `=` inside a value.
- Years: `2013-2019` (closed range), `2013-` (still in production), or `2013` (a single year). Use **model years** as sold in the Middle East / North America when they differ from calendar years.

### `make` — a manufacturer (brand)

```
make Toyota | country=JP | ar=تويوتا | logo=toyota | regions=ly,mena,gcc,global | years=1937- | aliases=تويوتا,toyota motor
```

| key | required | meaning |
|---|---|---|
| head | yes | Canonical display name in Latin script, official spelling (`Mercedes-Benz`, `Škoda`, `Citroën`, `Land Rover`). |
| `country` | yes | ISO 3166-1 alpha-2 country of the brand (`JP`, `DE`, `CN`, `GB`, `US`, `KR`, `FR`, `IT`, `CZ`, `ES`, `SE`, `RO`, `RU`, `IN`, `MY`, `IR`, `TR`, `VN`, `TW`...). |
| `ar` | yes | Common Arabic name as used in Libya / the Arab world (`تويوتا`, `مرسيدس بنز`, `هيونداي`). |
| `logo` | yes | Slug from `logo_slugs_v2.8.0.txt` (the car-logos-dataset used by the app), or `none` when the brand has no logo there. Never invent a slug. |
| `regions` | yes | Where the brand is commonly sold. Codes below. Put `ly` when the brand is common in Libya. |
| `years` | no | Years the brand produced cars (`1937-`, `1982-2011`). |
| `aliases` | no | Other spellings / abbreviations / Arabic spellings users may type (`vw,فولكس فاجن`). Do not repeat the head. |
| `id` | no | Stable identifier. Default: slug of the head (`land-rover`). Only set it if two brands would collide. |
| `parent` | no | `id` of the parent brand when this is a sub-brand listed separately (e.g. `Range Rover` → `parent=land-rover`). |
| `rank` | no | 1–999. Popularity in **Libya / North Africa** (1 = most common). Only for brands that are really common there. |

### `model` — a vehicle model of the current `make`

```
model Land Cruiser | body=suv | years=1951- | aliases=لاند كروزر,لاندكروزر,LC | markets=global
```

| key | required | meaning |
|---|---|---|
| head | yes | Model name without the brand (`Corolla`, `3 Series`, `C-Class`, `Hilux`). |
| `body` | yes | Body types, codes below. |
| `years` | yes | Production model-year range of the nameplate. |
| `aliases` | no | Arabic spellings, older/regional names, legacy spellings (`Series 3`, `Mazda3`). |
| `markets` | no | Region codes where this model is (or was) sold. Omit when global. |

### `gen` — a generation of the current `model`

```
gen E170 | years=2014-2019 | label=11th generation | trims=XLi,GLi,SE,Limited
```

| key | required | meaning |
|---|---|---|
| head | yes | Widely recognised generation code or name (`E170`, `J200`, `Mk7`, `W205`, `F30`, `DN8`). If there is no code, use `Gen 3` style or the year span (`2015 facelift`). |
| `years` | yes | Model years of this generation. Generations of one model should not overlap by more than a year. |
| `label` | no | Short human label (`10th generation`, `facelift`). |
| `body` | no | Only if it differs from the model's `body`. |
| `markets` | no | Only if this generation was market-specific. |
| `trims` | no | Common trim names for the generation (GCC/Libya trims first when they exist). |

### `eng` — an engine / powertrain option

Placed after a `gen` it belongs to that generation. Placed after a `model` but before its first `gen`, it applies to the whole model (use this when generations are not listed).

```
eng 1.6 | fuel=petrol | code=1ZR-FE | cyl=4 | kw=90 | hp=122 | trans=MT,CVT | drive=FWD
eng 2.5 | fuel=hybrid | code=A25A-FXS | cyl=4 | trans=CVT | drive=FWD,AWD
eng ev | fuel=ev | kw=150 | trans=SINGLE | drive=FWD
```

| key | required | meaning |
|---|---|---|
| head | yes | Displacement in litres with one decimal (`1.6`, `2.0`, `5.7`; 0.5–16.0 so heavy-truck engines fit), or `ev` for battery-electric. Diesel mild hybrids use `fuel=mhev` (the format has one fuel per engine). |
| `fuel` | yes | Fuel/powertrain code below. |
| `code` | no | Manufacturer engine code (`1ZR-FE`, `G4FC`, `EA888`, `M274`, `B48`). Only when you are confident. |
| `cyl` | no | Number of cylinders. |
| `kw` / `hp` | no | Power. Give at most one representative value; omit if unsure. |
| `trans` | no | Transmission types offered with this engine, codes below. |
| `drive` | no | Drive types offered with this engine, codes below. |
| `turbo` | no | `1` when turbocharged/supercharged. |
| `markets` | no | When the engine was only sold in some regions (e.g. `gcc,mena` for a GCC-spec V6). |

### `wmi` — VIN World Manufacturer Identifier (only in `wmi.vdsl`)

```
wmi JTD | make=toyota | country=JP
wmi WVW | make=volkswagen | country=DE | note=passenger cars
```

The head is the 3-character WMI, or a 2-character prefix used as a fallback. `make` is a manufacturer `id`, or a comma-separated list of ids when one WMI is shared by several brands of a group (`make=chrysler,dodge,jeep`); the app then asks the user to pick the brand.

## Codes

- **body**: `sedan`, `hatchback`, `liftback`, `wagon`, `coupe`, `convertible`, `roadster`, `suv`, `crossover`, `pickup`, `van`, `minivan`, `truck`, `bus`
- **fuel**: `petrol`, `diesel`, `hybrid` (full hybrid HEV), `mhev` (mild hybrid), `phev` (plug-in hybrid), `erev` (range-extender EV), `ev` (battery electric), `lpg`, `cng`, `fcev` (hydrogen fuel cell), `flex` (E85 flex-fuel)
- **trans**: `MT` (manual), `AT` (torque-converter automatic), `CVT`, `DCT` (dual clutch), `AMT` (automated manual), `SINGLE` (single-speed EV reduction gear)
- **drive**: `FWD`, `RWD`, `AWD`, `4WD` (part-time / selectable 4x4 with transfer case)
- **regions / markets**: `ly` (Libya), `mena` (Middle East & North Africa), `gcc` (Gulf), `na` (North America), `latam`, `eu` (Europe), `uk`, `ru` (Russia/CIS), `cn` (China), `jp`, `kr`, `in` (India), `asean`, `au` (Australia/NZ), `af` (Sub-Saharan Africa), `global`

## Accuracy rules

1. Only write facts you are confident about. **Omit** a value (engine code, power, trims) rather than guess it.
2. Never invent a model, generation or engine. A shorter, correct list is better than a longer, wrong one.
3. Do not claim diagnostic support. The catalog describes vehicles only; OBD capability is discovered from the car at runtime.
4. Prefer the variants sold in Libya, North Africa and the GCC when a model differs by market (e.g. GCC-spec engines), and mark market-only engines with `markets=`.
5. Keep official spelling in the head and put every other spelling (including Arabic) in `aliases`.
