# Project status

Updated 2026-12-27. "Tested" means an automated check passes. "Visually verified" means rendered
images were inspected. "Performance verified" needs a real GPU, so nothing rendered has it.

| Feature | Status |
|---|---|
| Vehicle physics: suspension, tyres, drivetrain, ABS/TC/stability, three handling presets | Tested |
| Keyboard driving, reset, recovery, gearbox modes | Tested with simulated key events |
| Controller driving | Implemented; bindings checked, **never tried with a controller** |
| Valley Stream slice: 224 cells, 64.6 km of road, 5,374 buildings | Tested, visually verified |
| Proving ground | Tested, visually verified |
| Cell streaming with route prediction | Tested to 150 mph headless |
| Cameras: chase, far, hood, bumper, cockpit, orbit | Implemented; far and bumper not inspected |
| Display, minimap, telemetry, streaming overlay | Visually verified |
| Races: Shakedown, Central Run, Sunrise Loop | Tested grid to flag, all cars AI-driven |
| Garage: paint, wheels, 12 part upgrades, tuning; save file | Tested (logic), garage visually verified |
| PBR materials, facades with rooms, instanced building parts | Tested (structure), visually verified |
| Raymarched clouds, inverse-square lights, bounce light | Visually verified |
| Grass and leaves around the camera | Tested, visually verified |
| Spray, smoke, sparks, exhaust, steam, rain splashes, light trails | Tested that they switch on and off; spray, smoke, skid marks, sparks and tail-lamp light visually verified; the rest not inspected closely |
| Weather: 6 presets | After rain, rain, dusk, overcast and day visually verified |
| Sound | Implemented; **never listened to** |
| Linux build | Exported; race start visually verified |
| Windows build | Exported; **never run** |
| Traffic, pedestrians, police, story, characters, damage, motion blur, multiplayer | Planned |
| Console versions | Blocked on platform approval |

**No person has played this yet.** Handling feel, difficulty and fun are open questions.
