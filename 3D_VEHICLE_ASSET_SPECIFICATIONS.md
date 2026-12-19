# 3D vehicle asset specifications

Rules for any model shown in the Virtual Garage. `GlbValidator` and the engine enforce the items marked **E**; a file that breaks them is refused.

## 1. File

| Item | Rule | |
|---|---|---|
| Format | glTF 2.0 binary (`.glb`), one self-contained file | **E** |
| External links | None: no `uri` in buffers or images | **E** |
| File size | Target 3 MB or less, at most 24 MB | **E** (24 MB) |
| Compression | None, `KHR_mesh_quantization`, or `EXT_meshopt_compression` | **E** |
| Not supported | Draco, KTX2/Basis, other required extensions | **E** |

Material extensions that work: clearcoat, sheen, iridescence, transmission, volume, ior, specular, anisotropy, emissive strength, unlit, texture transform. The full list is `GlbValidator.supportedExtensions`.

## 2. Geometry and textures

| Item | Target | Limit |
|---|---|---|
| Triangles | 40,000–100,000 | 400,000 **E** |
| Vertices | under 80,000 | 400,000 **E** |
| Nodes | under 100 | 4,000 **E** |
| Meshes | under 60 | 2,000 **E** |
| Materials | under 25 | 200 **E** |
| Texture size | 1024, body details 2048 | 4096 **E** (PNG and JPEG) |
| Images | under 8 | 32 **E** |

- Textures: JPEG, PNG or WebP. Use WebP or JPEG for colour and PNG for normal maps.
- No hidden CAD parts, no duplicate faces, smooth normals on body panels.
- There is no level-of-detail support. One well-optimised mesh is expected.

## 3. Units, position, direction

- Metres. A 4.7 m car is 4.7 units long. A file whose length is under 1 or over 30 is scaled to 4.7 as a rescue only.
- **+Y up, +Z forward** (the car faces +Z), **+X is the car's left**. This is the glTF standard.
- The engine centres the car and puts its lowest point on the floor.

## 4. Node names

| Node | Meaning |
|---|---|
| `body` | Fixed body |
| `door_front_left`, `door_front_right`, `door_rear_left`, `door_rear_right` | Doors, origin on the hinge. Glass, mirror and handle are inside the door's node |
| `hood`, `trunk`, `tailgate`, `sunroof` | Origin on the hinge. Use `trunk` or `tailgate`, not both |
| `wheel_front_left`, `wheel_front_right`, `wheel_rear_left`, `wheel_rear_right` | Origin at the hub |
| `spin` (child of each wheel) | Everything that turns; axis X |
| `rim_design_1`, `rim_design_2`… (inside `spin`) | Alternative rims; one is shown at a time |
| `brake` (child of each wheel) | Does not turn |
| `steering_wheel` | Extra `axis: [x, y, z]` is its turning axis |
| `interior` | Seats and dashboard |
| `camera_driver` | Empty node at the driver's eyes |
| `hotspot_engine`, `hotspot_cooling`, `hotspot_battery`, `hotspot_brakes`, `hotspot_transmission`, `hotspot_fuel`, `hotspot_exhaust` | Empty nodes just outside the surface |

Left and right are the car's own sides. A missing node simply removes its control from the app.

## 5. Material names

| Name | Used for | Changed by the user |
|---|---|---|
| `paint` | Painted panels only | Colour and finish |
| `glass` | Windows; `alphaMode: BLEND` | Tint |
| `rim` | Visible rim faces | Colour and finish |
| `seat` | Seats | Colour and material |
| `interior` | Cabin panels | Colour |
| `headlight`, `taillight`, `turn_left`, `turn_right` | Lamps, each its own material | On and off |

Other materials may have any name and are not changed.

**Material mapping.** A file with other names needs `materialMapping` in its metadata:

```json
{ "paint": ["CarPaint", "Body_Color"], "glass": ["Window"] }
```

Do not bake the car's colour into a `paint` texture: the app multiplies it by the chosen colour.

## 6. Animations

- One clip per opening part, named `<node>_open`, from closed to open, about 0.9 s.
- It must move only that node. The app plays it backwards to close.
- A part without its clip is not offered.

## 7. Cabin and views

- The interior view needs both `interior` and `camera_driver`.
- The cabin must look closed from the inside: roof lining, door panels, floor.
- The seven outside views need nothing from the file.

## 8. Metadata

Each model has an entry like this (bundled ones use `asset` instead of `url`):

```json
{
  "id": "toyota-camry-xv70-sedan",
  "version": "1.0.0",
  "format": "glb",
  "url": "https://…/camry.glb",
  "sizeBytes": 2810000,
  "sha256": "…",
  "coverage": {
    "kind": "vehicle",
    "make": "Toyota", "model": "Camry",
    "generationId": "…", "yearFrom": 2018, "yearTo": 2024,
    "bodyType": "sedan", "trims": ["SE", "XSE"], "markets": ["na"]
  },
  "materialMapping": {},
  "source": "Vendor name",
  "license": { "name": "…", "attribution": "…", "redistributable": true },
  "verification": "approved",
  "publication": "published"
}
```

- `generationId` is the id from the app's vehicle catalogue; `bodyType` uses the catalogue codes.
- An entry without size, checksum, source or licence is ignored.
- Capabilities are read from the file itself. They are not taken from metadata, so they cannot be wrong.

## 9. Licence and attribution

Before approval, record the licence text, its source, its date and who bought it. It must allow commercial use in an app and storing the file on users' phones. Check these separately:

- Does the licence end with a subscription? Then cached copies must be removable.
- Must the file be protected from extraction? The app's cache is private but not encrypted.
- Does the design or badge need the manufacturer's permission?

If attribution is required, put it in `license.attribution`; the app shows it in the model details.

## 10. Check, optimise, publish

1. **Check** the file with the [Khronos glTF Validator](https://github.khronos.org/glTF-Validator/): no errors.
2. **Optimise:** remove hidden parts, merge materials, simplify, then quantize or use Meshopt.
3. **Compare** with photos of the car from six sides. Write down the differences.
4. **Try it** in the garage: every part, every paint finish, the cabin, and all nine scenes.
5. **Review:** a second person confirms the car, the years, the trims and the licence.
6. **Publish** with a new `version`. Never change a file under the same version: phones keep it by version and checksum.

A model stays in `review` until step 5 is done; the app tells the user it is not approved and does not show it. AI-generated models follow the same steps and start in `review`.
