# CarImagesAPI — features analysis

Researched 2026-12-20, read-only: no account, no key, no purchase. Sources are the official pages: [home](https://carimagesapi.com/), [docs](https://carimagesapi.com/docs), [3D](https://carimagesapi.com/cars-3d), [pricing](https://carimagesapi.com/pricing), [terms](https://carimagesapi.com/terms), [fleet](https://carimagesapi.com/fleet), [3D demo](https://carimagesapi.com/examples/trellis/), and the public loader [`carimages.js`](https://carimagesapi.com/assets/js/carimages.js).

One public demo model was downloaded with the owner's approval (`renault-clio-prod.glb`, 1,375,620 bytes) to check its structure. It was kept in a temporary folder, never added to the app, and deleted afterwards.

**Not documented** means the official pages do not say. It must be checked with a real key.

---

## 1. Features investigated

| Feature | Available | Plan | Notes |
|---|---|---|---|
| Vehicle catalog | Yes | All | `GET /api/v1/makes` (206 makes), models, generations |
| Vehicle search | Fuzzy, inside `/image` and `/api/v1/signed-url` | All | Ignores case, accents, hyphens and word order; translates names ("Série 3") |
| Manufacturer lookup | Yes | All | `GET /api/v1/makes/{slug}` (404 if unknown) |
| Model lookup | Yes | All | `GET /api/v1/makes/{make}/models` → `year_start`, `year_end`, `generation_count` |
| Generation lookup | Yes | All | `GET /api/v1/makes/{make}/models/{model}` → `generations[]` with `slug`, `name`, years, `body_type`, `views`, `images` |
| Model year matching | Yes, closest | All | Generation covering the year, else the closest by year, else the newest. **Silent:** it does not say it picked another generation |
| Interactive 3D models | Yes, "3D · beta" on the demo page | All, watermarked on Free | One GLB per generation, "generated from its catalog image" |
| GLB model API | Yes | All | `GET /api/v1/vehicles/{make}/{model}/{gen}/model` with key **and** secret. JSON "with the model URL + watermarked / fallback flags": field names **not documented** |
| REST API | Yes | All, including Free | Every call counts as one request |
| JavaScript loader | Yes | All | `carimages.js` with `data-ci-*` attributes; uses Google `model-viewer` 3.5.0 from `ajax.googleapis.com` |
| Signed URLs | Yes | All | HMAC-SHA256 with the secret; `expires` as Unix time; example 300 s; no stated maximum |
| Vehicle image API | Yes | All | `GET /image` (302 to the CDN) and `/api/v1/vehicles/…/image` |
| Camera angles (2D) | 8 | All | `front34` (default), `front34-r`, `front`, `side`, `side-r`, `rear34`, `rear34-r`, `rear` |
| Paint colours | 6 + original | All (cars only) | `silver, black, grey, blue, red, white`. **2D only** |
| Manufacturer logos | Yes | All, free of charge | `/brand-logo?make=` and `/api/v1/makes/{slug}/logo`, cached 30 days |
| Global CDN | Yes | All | `cdn.carimagesapi.com`; assets `max-age` 1 year, immutable |
| Image formats | WebP, PNG, JPG | Free: WebP only, watermarked | PNG is transparent; WebP and JPG on white |
| Image resolutions | 200, 400, 800, 1200, full (1536×1024) | All | Closest size at or above the request |
| Lighting options | Loader only (`data-ci-light` 1–10 exposure) | — | None for 2D images or GLB files |
| Background options | Loader only (`data-ci-backdrop` presets or CSS) | — | Client side, not in the files |
| Rotation controls | Loader only (`data-ci-speed` 6–70 °/s or off) | — | Our engine has its own |
| Zoom controls | `model-viewer` defaults | — | Our engine has its own |
| Authentication | Key `ci_…` + secret | All | Four modes: public `key=`, loader, signed URL, REST with `X-Api-Secret` |
| Domain allowlist | Yes | Paid ("domain lock") | Browser Referer/Origin only; the secret bypasses it |
| Request limits | Free 60/min and 5,000/month; paid 25,000/month, no per-minute limit; Business unlimited | — | Over quota: `/image` serves a placeholder; REST returns 429 |
| Caching policy | Server/CDN caching "allowed and recommended" while subscribed | — | Delete when the subscription ends (terms §10). Device caching of GLBs **not addressed** |
| Licensing | Non-exclusive, non-transferable, revocable, own applications only, while subscribed | — | No redistribution as a library or dataset, no resale, no bulk download, no competing product |
| Commercial use | "Built for commercial use" (home) | — | Terms do not address it explicitly |
| Free and paid plans | Free, Pro Cars, Pro Motos, Pro Combined, Business, Enterprise | — | See §3 |

## 2. Model structure (checked on the demo file)

| Property | Found |
|---|---|
| Format | glTF 2.0 binary, written by `trimesh` |
| Nodes | 2: `world` → `geometry_0` |
| Meshes | 1 mesh, 1 primitive, 10,812 triangles, 7,919 vertices |
| Attributes | `POSITION`, `TEXCOORD_0` only. **No normals**: renders faceted unless computed |
| Material | 1, unnamed: base colour texture, roughness 1, metalness left at the glTF default of **1** (renders almost black under image lighting) |
| Texture | 1 embedded PNG, 1.09 MB |
| Extensions | None (no Draco, no KTX2, no meshopt) |
| Animations | 0 |
| Scale | About 1 unit long (−0.50…+0.50 on Z), Y up. **Not metres** |
| Orientation | Front at +Z (the low bonnet is at +Z), the same as our engine |
| Ground | The wheels are the lowest points, so placing the model's bottom on the floor puts the tyres on the road |
| Wheels, doors, lights, hood, trunk, steering wheel, interior | **None separate.** One fused mesh |
| File size | 1.38 MB; the demo page quotes about 1.5 MB "prod" and 4.6 MB "max" |

Other demo files (HEAD only): Audi S7 1,519,508 B, BMW X5 1,470,284 B, Hyundai Tucson 1,451,544 B, Lamborghini Essenza SCV12 1,771,424 B.

**Watermark:** on the Free plan the text "carimagesapi.com" is baked into the texture (sides, roof, underside) and "survives download" ([3D page](https://carimagesapi.com/cars-3d)). Paid car plans get clean files.

**Paint:** "3D models keep the original paint". The colour parameter changes 2D images only.

## 3. Plans

| Plan | Price (excl. VAT) | Requests | 3D | Images |
|---|---|---|---|---|
| Free | $0, no card | 5,000/month, 60/min | Watermarked | WebP only, watermarked |
| Pro Cars | $490/year; $49 monthly (the card shows $41) | 25,000/month | Clean | PNG, WebP, JPG, transparent |
| Pro Motos | $490/year | 25,000/month | No | Motorcycles only, no colours |
| Pro Combined | $828/year; $83 monthly | 25,000/month | Clean | Cars and motorcycles |
| Business | $1,490/year; $149 monthly | Unlimited | Clean | Priority support |
| Enterprise | On request | Custom | Clean | SLA, on-premise, custom paints |

Overage billing: not documented.

## 4. Coverage of the test vehicles

Seen through the homepage's search box (`/api/v1/search/vehicles`, an undocumented endpoint, used here only to look, never in the integration). Every result said `has_3d: true`.

| Vehicle | Generations listed |
|---|---|
| Hyundai Sonata | DN8, LF, YF, NF, EF, Y3 |
| Kia Sportage | NQ5, NP, QL, SL, JE/KM, NB7 |
| Toyota Camry | XV80, XV70, XV50, XV40 and more (list cut at 10) |
| Volkswagen Golf Mk4 | "MK4/A4/1J", 1997–2006 |
| BMW 3 Series | G20/G21/G28, F30, E90, E46, E36 (list cut at 10) |
| Mercedes-Benz C-Class | BR206, BR205, BR204, BR203, BR202, AMG |

The search for "Golf IV" and "Golf 1999" returned nothing. The backend therefore needs a reviewed name mapping, not fuzzy search alone. Confirm the list with a key through `GET /api/v1/makes/{make}/models/{model}`.

## 5. Integration test results

| Test | Result |
|---|---|
| Demo GLB passes the app's `GlbValidator` limits (size, triangles, textures, no external links) | Yes by its numbers. No Draco or KTX2 |
| Engine shows a one-piece model level while driving, road moving at speed | Engine test passes |
| Engine shading fix keeps the texture object unchanged | Engine test passes |
| App: matching, placeholders, errors, signed-URL expiry, cache limits, offline copy | 20 tests pass (`test/carimages_integration_test.dart`) |
| App: Driving Mode with a provider model (fit, notes, swap to turning wheels) | 4 widget tests pass |
| Real API calls | **Not run**: no key. See `CARIMAGES_API_BACKEND_REQUIREMENTS.md` §15 |
| Real model in the simulator | **Not run**: the iOS build fails on this Mac (CocoaPods missing); see the implementation report |

## 6. Model quality assessment

| Aspect | CarImagesAPI 3D | Bundled DriveScope models |
|---|---|---|
| Resemblance to the user's real car | **High** in shape and proportions: the actual make, model and generation | Body type only (sedan, SUV…) |
| Geometry | About 11 k triangles, smooth but soft. Fine details (badges, grilles, lights) come from the texture, not the mesh | 30–65 k triangles, modelled parts |
| Materials | One baked texture with the photo's lighting. No real glass, chrome or paint. Our shading fix makes it look painted, not metallic | Separate paint, glass, rims, lights, interior |
| Moving parts | None | Wheels, doors, hood, trunk, lights, steering |
| Paint change | No | Yes |
| Interior view | No | Yes (generic cabin) |
| Watermark | Yes on Free | None |
| Size | 1.4–1.8 MB, downloaded once per generation | 0.2–1.1 MB, bundled |
| Licence | Subscription, revocable, delete at the end | CC BY 4.0 and original work, permanent |

## 7. Limitations

1. 3D is labelled beta, and the 3D endpoint's JSON fields are undocumented.
2. Models are generated from a single photo: no separate parts, the hidden sides are inferred, and the lighting is baked in.
3. Year matching silently picks the closest generation.
4. There is no placeholder flag for 2D images.
5. The watermark is in the model on the Free plan.
6. The licence ends with the subscription. Using cached assets after that is called infringement.
7. The terms do not cover mobile 3D use, attribution or modification.

## 8. Integrated in the app

- Provider candidates through our own `GET /garage/models/`: provider, generation, watermark, placeholder, generated-from-photo, signed-URL expiry, cache permission, 2D photos.
- Honest matching: never «تطابق تام» for a generated shape; the placeholder is never shown as the user's car; a different generation needs approval.
- Real-length scaling and a shading fix in the engine, without touching the texture.
- One-piece models stay level (no lean pushing the tyres into the road); a setting swaps in the body-type model with turning wheels while driving.
- Distinct messages for rate limit, refused access, expired link, offline and no model.
- Device copies only while `cacheUntil` allows; offline use of an allowed copy.
- 2D photo as a loading preview and as a fallback before the saved photo, with a nearest-colour version only after the user taps it.

## 9. Suitable later

- Transparent PNG photos for vehicle lists (paid plans).
- Manufacturer logos from `/api/v1/makes/{slug}/logo` (free of charge), if the existing `VehicleBrandLogo` source is ever missing one.
- Using the provider's 8 photo angles as camera previews in the camera sheet.

## 10. Recommendations

1. Build the backend part (`CARIMAGES_API_BACKEND_REQUIREMENTS.md`) on the **free plan** first, and decide on a paid plan only after you have seen the watermarked models in the app.
2. Before any store release, get the provider's written answer on mobile 3D use and caching, and check the trademark question for real-car shapes.
3. Keep the bundled models. They are the only ones with moving parts, and they are the fallback for every failure.
4. Keep the default «مجسّم سيارتي» while driving. Users who prefer turning wheels can switch to «نوع الهيكل بعجلات تدور».
