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
| `game/traffic` | `LaneNet` (lanes, turns, signals from the road graph), `Traffic` and `Pedestrians` (simulation), `TrafficBody` (physical stand-in near the player), `TrafficView` and `PeopleView` (drawing) |
| `game/racing` | `RaceLine` (path and target speeds), `AiDriver`, `Race` (rules) |
| `game/save` | Versioned save, written atomically with one backup |
| `game/ui`, `game/cameras` | Menus, display, minimap, cameras |

**Conventions.** Metres, seconds, kilograms. +x east, y up, +z south. Yaw 0 faces +z. A vehicle faces
its own +z, so its right is -x. Physics runs at 120 Hz.

**Look.** `Materials` builds every material by name. Surfaces sample one set of texture arrays
(`pbr.gdshaderinc`; layer order is shared by `tools/make_pbr.py`, `Materials.LAYERS` and the shader).
Building walls are flat quads: `facade.gdshader` draws windows and rooms from per-wall data, and
`tools/world_builder/kit.py` places solid parts, drawn by `PropLibrary` with one MultiMesh per cell
and kind. `GroundCover` scatters grass, `VehicleFx` and `AmbientFx` own the particles and trails.
`Settings.quality` 0 to 2 switches the costly parts. Shader globals: `wetness`, `night`, `rain`,
`clock_s`, `detail` (quality) and `wake` (player position and speed).

**Traffic and people.** Both simulations run headless and write plain transforms; the views copy them
into MultiMeshes. A traffic car moves along its lane as data. Within 55 m of the player a rigid body on
layer 4 carries its shape; the first contact releases that body into ordinary physics. Signals come from
one formula shared by `LaneNet.signal_state` and `signal.gdshader`: change both together. Pedestrians have
no skeleton: `ped.gdshader` bends the mesh, using the limb number stored in UV.y by `build_people.py`.

**Motion blur.** `MotionBlur` is a CompositorEffect that runs `motion_blur.glsl` on the velocity buffer.

**Colours in shaders.** The engine converts a `Color` parameter from sRGB. Pass linear values as `Vector3`.

**Headless rule.** Gameplay must run without a renderer; `Drive.visuals` is false in tests.

**Cell states.** far -> queued -> loading (worker) -> building (time-sliced) -> ready. Collision is
built before any mesh. Cells unload only after leaving the radius plus 72 m for 1.5 s.

**Field of view.** Settings are horizontal degrees; Godot takes vertical. `DriveCamera.vertical_fov`
converts: 75 horizontal is 46.7 vertical at 16:9.
