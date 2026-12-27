# Changelog

## Browser garage 0.1.0 - 2026-12-27
- **`prototypes/garage`:** a separate one-file browser prototype. Nothing in the Godot game changed.
- Build: 8 body part groups, 6 wheel designs, 7 paint finishes on 6 zones, up to 40 decal layers placed on the car, stance, underglow, tint, lamp and exhaust-flame colours.
- Tune: 8 engines, 6 kinds of boost, 7 upgrade tracks, gears, grip balance, nitrous, with a dyno graph. Any part fits any car; too much boost overheats and bad gears are slow. The figures come from running the driving physics.
- Drive: a made-up wet city at night with a drift lot, an elevated line, props that fly, drift points, 0-60 and quarter-mile times. Keyboard and touch.
- Builds are saved in the browser and shared as text codes.

## 0.5.0 - 2026-12-27: a second hero car
- **V10 Prototype:** an original mid-engine car you can pick under Garage, Car. Own body, cockpit, dials, three wheel designs, ten-cylinder engine sound, handling and camera positions. The Vesper stays the default.
- Each car keeps its own paint, set-up and parts. Older saves load, and their choices stay with the Vesper.
- Rivals drive the same model as you.
- **Fixed: awnings, porches, downpipes, meters and door steps were missing from most buildings since 0.4.0.** They were built facing inwards, hidden behind the wall. A new test checks that each one is on the outside.
- Shop fronts get cornices and roof edges, some houses a deep porch, and larger buildings a canopy over the door.
- `tools/check_wheel_clearance.py` measures the gap between tyres and body through steering and suspension travel.

## 0.4.1 - 2026-12-27: real roofs and yards
- **Roof colours everywhere:** 5,294 of 6,388 roof sections take their colour from the USDA aerial photo of July 2024 (was 1,457). It replaces the 2012 NOAA photo.
- **Real car parks and yards:** 93,034 m2 of car parks and 76,132 m2 of paved yards and forecourts, found where two aerial photos agree, replace invented lawn. Larger lots get stall lines and parked cars; their layout is generated.
- Service lanes are paved a little past each end, so none stops on its own kerb.
- New tools: `fetch_naip.py`, `measure_ground.py`. Removed: `fetch_photo.py`.

## 0.4.0 - 2026-12-27: the real neighbourhood
- **Measured roofs:** 5,015 of 5,374 buildings take wall height, roof shape (flat, gable, hip), ridge direction and separate wings from the USGS aerial laser survey of 2014. Against the raw laser points the typical roof error falls from 1.84 m to 0.24 m.
- **Real trees:** 5,350 trees stand where the survey found them, at their surveyed height and crown width. They replace 8,595 randomly placed ones.
- **Roof colours:** taken from public-domain NOAA aerial photos where those reach (the southern third), and from laser return strength for other flat roofs.
- **Shop signs match the trade:** a bay shows a sign for the kind of business the map data records there. All names are still invented; the sign sheet grew from 32 to 64.
- Halls and churches with pitched roofs are no longer dressed as metal sheds.
- Fixed: a car parked at the kerb of a tight bend could stand on the centre line.
- New tools: `fetch_lidar.py`, `fetch_photo.py`, `measure_buildings.py`, `check_world.py` in `tools/gis`.

## 0.3.0 - 2026-12-27: living streets
- **Traffic:** up to 44 cars follow the real street graph. They keep their distance, obey signals and stop signs, give way at junctions, indicate, brake for you, sound the horn and drive round a blocked lane. Hit one and it becomes a free body with real mass.
- **Pedestrians:** up to 30 people in five original body types walk the pavements, cross with the signals or in a gap, jump out of the way, carry umbrellas in rain, and get up again if knocked down.
- **Motion blur:** per-pixel, from the velocity buffer. Off, subtle or strong; the player's car stays sharp.
- **Controls:** H shows every shortcut while driving, T changes traffic, M changes motion blur. Esc goes back in the main menu.
- Settings for traffic, pedestrians and motion blur. Checks in `tests/test_traffic.gd`.

## 0.2.1 - 2026-12-27: photo-scanned surfaces
- **Photo scans:** asphalt, concrete, grass, brick, corrugated metal, bark, wood and fallen leaves come from Poly Haven scans (CC0), tiled at their true size.
- `tools/fetch_scans.py` downloads the pinned scans and checks their MD5.

## 0.2.0 - 2026-12-27: visual overhaul
- **Materials:** a 12-layer PBR texture library (colour, normal, occlusion, roughness, height) replaces flat colours on roads, walls, roofs, props and trees. Road parallax at high quality.
- **Buildings:** recessed windows with rooms behind the glass, stocked shop interiors, shutters, garage doors, weathering. About 12 kinds of instanced parts: steps, porches, chimneys, gutters, fences, awnings, rooftop units, bins, shrubs, drains, manholes.
- **Car:** 43,000-triangle coupe with projector headlamps, LED tail lamps, mesh grille, glowing brake discs, and a cockpit with working gauges and map screen.
- **Sky and light:** raymarched clouds, inverse-square lamps and headlamps, light bounced from the ground.
- **Ground cover:** grass blades and fallen leaves scattered around the camera on worker threads; they move in the car's wake.
- **Effects:** lit flipbook smoke, tyre spray, droplets, exhaust, sparks, dust, leaves, rain splashes, manhole steam; Trail3D ribbons for tail lamps and wet tyre tracks.
- Checks for textures, shaders, props, ground cover and effects (`tests/test_visual.gd`).
- Fixed: wood, bark and lamp posts rendered nearly black because their linear colours were converted from sRGB twice.

## 0.1.0 - 2026-12-27
- Vehicle model, original coupe, three handling presets, telemetry.
- Valley Stream slice and proving ground built from open data; streaming with route prediction.
- Six cameras, weather presets, driving display, menus, settings, garage, saves.
- Three races with AI opponents.
- Unit, world, game and vehicle tests; screenshot tool; Linux and Windows exports.
- Fixed while testing: invisible roads (shader), inside-out bumpers, hairpin and unreachable gate in Central Run, AI ignoring wet grip, wrong grid position, headlights blowing out pale cars.
