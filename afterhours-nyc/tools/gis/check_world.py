"""Compare the roofs of a built world with the raw lidar points.

  python -m tools.gis.check_world data/geo/valley_stream/area.json POINTS.npz data/world/valley_stream [OTHER_WORLD ...]

For points inside building outlines, prints the height error of the roof mesh above or below each one. This is an
end-to-end check of the pipeline (fit, builder, cell files), not an independent survey: the fit used the same points.
"""
import argparse, sys
from pathlib import Path
import numpy as np, shapely
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.world_builder.build_area import Area
from tools.world_builder.cellfile import read
from tools.world_builder.geom import polys

def main():
    ap = argparse.ArgumentParser(); ap.add_argument("area", type=Path); ap.add_argument("points"); ap.add_argument("worlds", nargs="+", type=Path); a = ap.parse_args()
    A = Area(a.area); d = np.load(a.points); k = np.isin(d["cls"], (1, 17)) & (d["ret"] == d["nret"]); P = d["p"][k].astype(float); P[:, :2] -= A.cfg["lidar"]["shift"]; P = P[np.random.default_rng(3).choice(len(P), 1500000, replace=False)]
    U = shapely.union_all([q.buffer(-.6) for b in A.load("buildings") if b.get("class") != "roof" for q in polys(b["g"]) if q.area > 8]); shapely.prepare(U); P = P[shapely.contains_xy(U, P[:, 0], P[:, 1])]; print(len(P), "roof points")
    for w in a.worlds:
        E = []
        for f in sorted(w.glob("c_*.cell")):
            h, raw = read(f); m = next((m for m in h["meshes"] if m["n"] == "roofs"), None); ox, oz, s = h["cx"]*h["size"], h["cz"]*h["size"], h["size"]
            if m is None: continue
            V = np.frombuffer(raw, "<f4", m["vc"]*3, m["p"]).reshape(-1, 3).astype(float); T = V[np.frombuffer(raw, "<i4", m["ic"], m["i"]).reshape(-1, 3)]; Q = P[(P[:, 0] > ox-20) & (P[:, 0] < ox+s+20) & (P[:, 1] > oz-20) & (P[:, 1] < oz+s+20)]-[ox, oz, 0]
            if not len(Q): continue
            pt = shapely.points(Q[:, :2]); tri = shapely.polygons(T[:, :, [0, 2]]); ti, pi = shapely.STRtree(pt).query(tri, predicate="contains"); A_, B, C = T[ti, 0], T[ti, 1], T[ti, 2]; q = Q[pi]
            den = (B[:, 0]-A_[:, 0])*(C[:, 2]-A_[:, 2])-(C[:, 0]-A_[:, 0])*(B[:, 2]-A_[:, 2]); u = ((q[:, 0]-A_[:, 0])*(C[:, 2]-A_[:, 2])-(C[:, 0]-A_[:, 0])*(q[:, 1]-A_[:, 2]))/den; v = ((B[:, 0]-A_[:, 0])*(q[:, 1]-A_[:, 2])-(q[:, 0]-A_[:, 0])*(B[:, 2]-A_[:, 2]))/den
            y = A_[:, 1]+u*(B[:, 1]-A_[:, 1])+v*(C[:, 1]-A_[:, 1]); top = np.full(len(Q), -np.inf); np.maximum.at(top, pi, y); ok = np.isfinite(top); E.append((top-Q[:, 2])[ok])   # highest roof over the point
        E = np.concatenate(E); e = np.abs(E); print(f"{w}: {len(E)} compared, median error {np.median(e):.2f} m, within 0.5 m {np.mean(e < .5):.0%}, within 1 m {np.mean(e < 1):.0%}, bias {np.median(E):+.2f} m")

if __name__ == "__main__": main()
