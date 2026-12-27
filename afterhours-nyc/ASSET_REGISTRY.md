# Asset registry

Every asset is original output of a script here unless noted. No AI image, model or audio service was used.

| Assets | Source | Rights | State |
|---|---|---|---|
| `assets/vehicles/v10.glb`, `wheel_v10_*` | `tools/blender/build_v10.py` | Project | 49k triangles; fictional design, no reference mesh. Wheel positions, tail lamps and exhaust layout follow ChatGPT's VS03 fit model |
| `assets/props/cornice`, `coping`, `canopy`, `porch_deep` | ChatGPT, delivery VS03, unchanged files | Project | Supplied by the owner 2026-12-27; not made by a script here |
| `assets/audio/engine_v10_*`, `pbr/gauge_v10.png` | `tools/make_audio.py`, `tools/make_car_maps.py` | Project | Synthesised |
| `assets/vehicles/vesper.glb`, wheels, brake | `tools/blender/build_vehicles.py` | Project | 43k triangles; fictional design, no reference mesh |
| `assets/vehicles/street_*.glb` | same | Project | Placeholder parked and traffic cars |
| `prototypes/garage` shapes, city, signs, sounds | Its own code, plus `assets/vehicles/*.glb` | Project | Prototype; shop names invented |
| `assets/people/*.glb` | `tools/blender/build_people.py` | Project | Prototype; five bodies lofted from numbers, no scan or reference mesh |
| `assets/props/*.glb` | `tools/blender/build_props.py` | Project | Prototype |
| `assets/textures/*.png` | `tools/make_textures.py` | Project | Shop names invented |
| `assets/textures/pbr/{albedo,normal,orh}.jpg` | `tools/fetch_scans.py`, `tools/make_pbr.py` | 8 layers Poly Haven, CC0; 4 layers project | Scan ids, authors and MD5 in `tools/scans.json` |
| `assets/textures/pbr/*.png` | `tools/make_pbr.py`, `tools/make_car_maps.py` | Project | Procedural |
| `assets/audio/*.wav` | `tools/make_audio.py` | Project | Placeholder; synthesised, not yet heard |
| `assets/fonts/BarlowCondensed-*` | The Barlow Project Authors | SIL OFL 1.1 | Final |
| `data/geo/valley_stream/source` | Overture 2026-12-16.0, USGS 3DEP terrain and 2014 laser survey, USDA NAIP aerial photos of 2022 and 2024 (roof colours and paved areas only); see `provenance.json` | ODbL; public domain | Source extract |
| `data/world/valley_stream` | `tools/world_builder` | ODbL (derived database) | Generated |
| `data/geo/proving_ground`, `data/world/proving_ground` | Authored here | Project | Fictional |
