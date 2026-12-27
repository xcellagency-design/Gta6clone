# Project status

Updated 2026-12-27. "Tested" means an automated check passes. "Visually verified" means rendered
images were inspected. "Performance verified" needs a real GPU, so nothing rendered has it.

| Feature | Status |
|---|---|
| Vehicle physics: suspension, tyres, drivetrain, ABS/TC/stability, three handling presets | Tested |
| In-game list of controls (H) | Tested against the key bindings, visually verified |
| Keyboard driving, reset, recovery, gearbox modes | Tested with simulated key events |
| Controller driving | Implemented; bindings checked, **never tried with a controller** |
| Valley Stream slice: 224 cells, 64.6 km of road, 5,374 buildings | Tested, visually verified |
| Building heights and roof shapes from the 2014 aerial laser survey (93 % of buildings) | Tested against the raw points, visually verified |
| Trees at surveyed positions; shop signs by recorded trade | Visually verified in a few places |
| Roof colours, car parks and yards from the 2024 aerial photo | Ground: 88 % of mapped car parks recognised; visually verified in a few places |
| Proving ground | Tested, visually verified |
| Cell streaming with route prediction | Tested to 150 mph headless |
| Cameras: chase, far, hood, bumper, cockpit, orbit | Implemented; far and bumper not inspected |
| Display, minimap, telemetry, streaming overlay | Visually verified |
| Races: Shakedown, Central Run, Sunrise Loop | Tested grid to flag, all cars AI-driven |
| V10 Prototype, selectable next to the Vesper | Driving tests, races and tyre clearance tested; visually verified; **sound never listened to** |
| Garage: car, paint, wheels, 12 part upgrades, tuning; save file | Tested (logic), garage visually verified |
| PBR materials, facades with rooms, instanced building parts | Tested (structure), visually verified |
| Raymarched clouds, inverse-square lights, bounce light | Visually verified |
| Grass and leaves around the camera | Tested, visually verified |
| Spray, smoke, sparks, exhaust, steam, rain splashes, light trails | Tested that they switch on and off; spray, smoke, skid marks, sparks and tail-lamp light visually verified; the rest not inspected closely |
| Weather: 6 presets | After rain, rain, dusk, overcast and day visually verified |
| Sound | Implemented; **never listened to** |
| Linux build | Exported; race start visually verified |
| Windows build | Exported; **never run** |
| Traffic: signals, stop signs, right of way, passing, collisions | Tested; driving and lamps visually verified, a crash not |
| Pedestrians: walking, crossing, dodging, falling and getting up | Tested; walking visually verified, the fall not |
| Motion blur | Visually verified in the chase camera |
| Browser garage (`prototypes/garage`): build, tune, test drive, touch controls | Tested in Node and headless Chromium at desktop and phone size, visually verified; **no real GPU or phone, sound never listened to, gamepad never tried** |
| Police, story, characters on foot, damage, multiplayer | Planned |
| Console versions | Blocked on platform approval |

**No person has played this yet.** Handling feel, difficulty and fun are open questions.
