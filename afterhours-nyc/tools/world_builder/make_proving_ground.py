#!/usr/bin/env python3
"""Writes a synthetic source extract for the test track, in the same schema as real data.

Local metric coordinates (x east, z south). Known geometry, so tests can assert against it:
  main straight   z=0,   x -700..700 (1.4 km)
  constant curves radius 125 m at both ends
  back road       z=250 with a 12 m crest at x=200 (slope test)
  crossroads      x=0, signalised
  esses           x=-350, three tight alternating bends
  skid pad        140 x 110 m of open asphalt
"""
import gzip, json, math
from pathlib import Path
import numpy as np

OUT = Path("data/geo/proving_ground"); (OUT/"source").mkdir(parents=True, exist_ok=True)
def dump(n, rows):
    with gzip.GzipFile(OUT/"source"/f"{n}.json.gz", "wb", mtime=0) as f: f.write(json.dumps(rows, separators=(",", ":")).encode())

segs = []
def road(name, cls, pts, joins, **kw):
    """joins: list of (index into pts, connector id)"""
    p = np.array(pts, float); d = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(p, axis=0).T))])
    segs.append({"id": "pg-"+name, "subtype": "road", "class": cls, "names": {"primary": name}, "connectors": [{"connector_id": c, "at": float(d[i]/d[-1])} for i, c in joins], "geometry": {"type": "LineString", "coordinates": [[round(x, 3), round(z, 3)] for x, z in pts]}, **kw})
arc = lambda cx, cz, r, a0, a1, n: [(cx+r*math.cos(math.radians(a)), cz+r*math.sin(math.radians(a))) for a in np.linspace(a0, a1, n)]
road("Main Straight", "primary", [(-700, 0), (-350, 0), (0, 0), (420, 0), (700, 0)], [(0, "W0"), (1, "E0"), (2, "X0"), (3, "P0"), (4, "E1")])
road("East Bowl", "primary", arc(700, 125, 125, -90, 90, 41), [(0, "E1"), (40, "E2")])
road("Crest Road", "primary", [(700, 250), (200, 250), (0, 250), (-350, 250), (-700, 250)], [(0, "E2"), (2, "X1"), (3, "S1"), (4, "W1")])
road("West Bowl", "primary", arc(-700, 125, 125, 90, 270, 41), [(0, "W1"), (40, "W0")])
road("Cross Street", "secondary", [(0, 0), (0, 250)], [(0, "X0"), (1, "X1")])
road("Esses", "residential", [(-350+42*math.sin(math.pi*3*t)*math.sin(math.pi*t), 250*t) for t in np.linspace(0, 1, 60)], [(0, "E0"), (59, "S1")])
road("Paddock Lane", "service", [(420, 0), (420, 60)], [(0, "P0"), (1, "P1")])
dump("segments", segs)
rect = lambda x, z, w, d: {"type": "Polygon", "coordinates": [[[x-w/2, z-d/2], [x+w/2, z-d/2], [x+w/2, z+d/2], [x-w/2, z+d/2], [x-w/2, z-d/2]]]}
b = []; r = np.random.default_rng(7)
def bld(x, z, w, d, h, **kw): b.append({"id": f"pg-b{len(b)}", "geometry": rect(x, z, w, d), "height": h, "sources": [{"property": "", "dataset": "synthetic"}], **kw})
for i in range(9): bld(-300+i*27+r.random()*4, -24, 11+r.random()*3, 9+r.random()*4, 6.5+r.random(), subtype="residential", **{"class": "house"})
for i in range(6): bld(40+i*24, -19, 22, 16, 5+3.4*(i % 3))
bld(250, -40, 60, 40, 8); bld(40, 60, 22, 30, 17, **{"class": "apartments", "subtype": "residential"}); bld(-45, 45, 40, 24, 11, subtype="education")
for i in range(5): bld(60+i*20, 285, 12, 10, 7, subtype="residential", **{"class": "house"})
dump("buildings", b)
pt = lambda x, z, c: {"id": f"pg-i{c}{x}{z}", "class": c, "geometry": {"type": "Point", "coordinates": [x, z]}}
dump("infrastructure", [pt(0, 0, "traffic_signals"), pt(10, 248, "stop"), pt(-10, 250, "stop"), pt(-60, 9, "fire_hydrant"), {"id": "pg-pad", "class": "parking", "geometry": rect(420, 115, 140, 110)}])
dump("places", [{"id": f"pg-p{i}", "geometry": {"type": "Point", "coordinates": [40+i*24, -19]}} for i in range(6)])
x = np.arange(-1100, 1101, 10.0); z = np.arange(-300, 601, 10.0); X, Zz = np.meshgrid(x, z)
hill = 12*np.exp(-((X-200)/110)**2 - (np.maximum(0, np.abs(Zz-250)-15)/55)**2)
np.savez_compressed(OUT/"source"/"dem.npz", z=(5+hill).astype(np.float32), transform=np.array([10, 0, -1105, 0, 10, -305.0]), crs="local")
(OUT/"source"/"provenance.json").write_text(json.dumps({"area": "proving_ground", "layers": {"all": {"provider": "synthetic, original work", "generator": "tools/world_builder/make_proving_ground.py"}}}, indent=1)+"\n")
(OUT/"area.json").write_text(json.dumps({"id": "proving_ground", "name": "Proving Ground", "crs": "local", "bbox_local": [-880, -90, 880, 330], "margin_m": 120, "seed": 4242, "cell_size_m": 128, "terrain_smooth": 1, "lot_fill": 0, "tree_density": .35, "attribution": "Original synthetic test track",
  "spawns": {"default": {"x": -640, "z": 3.6, "yaw_deg": 90}, "slope": {"x": 520, "z": 246.4, "yaw_deg": -90}, "skidpad": {"x": 420, "z": 115, "yaw_deg": 0}}}, indent=1)+"\n")
