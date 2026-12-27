# Architecture

```
tools/gis -> data/geo (source extract) -> tools/world_builder -> data/world (cells) -> game/streaming
tools/blender, make_textures, make_audio -> assets
data/vehicles, data/races (JSON) -> game/vehicles, game/racing
```

| Folder | Owns |
|---|---|
| `game/autoload` | `Settings` (options, input map), `Session` (activity, save), `Events` (signals) |
| `game/vehicles` | `VehicleController` runs physics from throttle, brake, steer and handbrake. Player input and `AiDriver` write only those four. Visuals, effects and audio only read |
| `game/streaming` | `WorldStreamer`, `CellFile` (worker-thread parser), `RoadGraph`, `AreaTerrain` (resident fallback) |
| `game/world` | `Drive`, the driving scene, plus weather, lamps, materials, props, map-edge barriers |
| `game/racing` | `RaceLine` (path and target speeds), `AiDriver`, `Race` (rules) |
| `game/save` | Versioned save, written atomically with one backup |
| `game/ui`, `game/cameras` | Menus, display, minimap, cameras |

**Conventions.** Metres, seconds, kilograms. +x east, y up, +z south. Yaw 0 faces +z. A vehicle faces
its own +z, so its right is -x. Physics runs at 120 Hz.

**Headless rule.** Gameplay must run without a renderer; `Drive.visuals` is false in tests.

**Cell states.** far -> queued -> loading (worker) -> building (time-sliced) -> ready. Collision is
built before any mesh. Cells unload only after leaving the radius plus 72 m for 1.5 s.

**Field of view.** Settings are horizontal degrees; Godot takes vertical. `DriveCamera.vertical_fov`
converts: 75 horizontal is 46.7 vertical at 16:9.
