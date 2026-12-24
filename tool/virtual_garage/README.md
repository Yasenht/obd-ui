# Building the driving mode's files

The app ships only the results in `assets/virtual_garage/`. Rebuild them in this order:

| Step | Command | Makes |
|---|---|---|
| 1 | `dart run tool/virtual_garage/build_models.dart` | Pickup, minivan, van, bus and truck bodies |
| 2 | `cd tool/virtual_garage/importer && npm install && node cars.mjs <folder>` | The modern cars, wheels for step 1, and `library.json` |
| 3 | `node places.mjs <folder>` | Places, light files and thumbnails, and their entries in `environments.json` |
| 4 | `cd ../engine && npm install && node build.mjs` | `engine.html` |

Step 2 needs `sedan.glb`, `coupe.glb`, `hatch.glb` and `suv.glb`. Step 3 needs `hdri/` and `tex/`. The sources and their licences are listed in `assets/virtual_garage/ATTRIBUTION.md`; they are not kept in the repository. Steps 2 and 3 also need `ffmpeg` and `cwebp`.

Step 1 resets the five bodies to their plain wheels, so always run step 2 after it.

**To add a car:** add its source to `cars.mjs`, build its parts with the names used by the others (`door_front_left`, `hood`, `wheel_front_left`, `hotspot_engine` and so on), and credit it in `ATTRIBUTION.md`. A part that is missing hides its button in the app.

**To add a place:** add it to `PLACES` in `places.mjs` and to `environments.json`, and its name to `GarageStrings`.
