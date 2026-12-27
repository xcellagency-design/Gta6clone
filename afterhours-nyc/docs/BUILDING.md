# Build and test

Needs Godot 4.8. Rebuilding assets also needs Python 3.13.

```bash
tests/run_all.sh                 # everything, about two minutes
tests/run_all.sh 'unit|vehicle'  # a subset; VERBOSE=1 lists every check
tests/shots.sh /tmp/shots race drive_night   # screenshots (names in tests/capture.gd)

tools/setup/install_godot.sh --templates
mkdir -p builds/linux builds/windows
godot --headless --path . --export-release Linux builds/linux/afterhours.x86_64
godot --headless --path . --export-release Windows builds/windows/afterhours.exe
```

Rebuild the world or assets:

```bash
python3.13 -m venv .venv && . .venv/bin/activate && pip install -r tools/gis/requirements.txt
python tools/gis/fetch_overture.py data/geo/valley_stream/area.json        # only to refresh source data
# only to refresh the survey tables (roofs, trees, ground); points and photo stay outside Git, about 300 MB
python tools/gis/fetch_lidar.py data/geo/valley_stream/area.json .cache/lidar.npz
python tools/gis/fetch_naip.py data/geo/valley_stream/area.json .cache/naip2024.npz
python tools/gis/fetch_naip.py data/geo/valley_stream/area.json .cache/naip2022.npz --item ny_m_4007319_sw_18_060_20220915
python -m tools.gis.measure_buildings data/geo/valley_stream/area.json .cache/lidar.npz --photo .cache/naip2024.npz
python -m tools.gis.measure_ground data/geo/valley_stream/area.json .cache/naip2024.npz .cache/naip2022.npz
python -m tools.world_builder.build_area data/geo/valley_stream/area.json  # about 80 s
python -m tools.gis.check_world data/geo/valley_stream/area.json .cache/lidar.npz data/world/valley_stream  # roof error
python tools/make_textures.py && python tools/fetch_scans.py && python tools/make_pbr.py --scans .cache/scans && python tools/make_car_maps.py && python tools/make_audio.py
pip install bpy && python tools/blender/build_vehicles.py && python tools/blender/build_v10.py && python tools/blender/build_props.py && python tools/blender/build_people.py
```

The builder stops if the road network splits, grades exceed limits or the ground has gaps. Use
`--out DIR` for experiments so committed cells stay unchanged.
