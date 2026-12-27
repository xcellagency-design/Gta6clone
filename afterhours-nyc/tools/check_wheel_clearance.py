"""Smallest gap between a car's tyres and its body over suspension travel and steering.

  python tools/check_wheel_clearance.py data/vehicles/v10_prototype.json [steer_deg] [min_mm]

The tyre is a solid cylinder at its true radius and width. The body triangles near each wheel are
sampled every 9 mm and measured at 7 heights and, for the front wheels, 17 steering angles."""
import json, struct, sys
from pathlib import Path
import numpy as np
root = Path(__file__).resolve().parents[1]; S = json.loads(Path(sys.argv[1]).read_text()); lock = float(sys.argv[2]) if len(sys.argv) > 2 else 48.; need = float(sys.argv[3]) if len(sys.argv) > 3 else 15.
b = (root/S["mesh"].replace("res://", "")).read_bytes(); n = struct.unpack_from("<I", b, 12)[0]; g = json.loads(b[20:20+n]); T = []; N = []
def acc(k):
    a = g["accessors"][k]; v = g["bufferViews"][a["bufferView"]]; t, c = {5126: ("<f4", 4), 5125: ("<u4", 4), 5123: ("<u2", 2), 5121: ("u1", 1)}[a["componentType"]]; m = {"VEC3": 3, "SCALAR": 1}[a["type"]]
    return np.frombuffer(b, t, a["count"]*m, 28+n+v.get("byteOffset", 0)+a.get("byteOffset", 0)).reshape(-1, m)
def walk(i, M):
    d = g["nodes"][i]; L = np.eye(4); x, y, z, w = d.get("rotation", (0, 0, 0, 1))
    L[:3, :3] = np.array([[1-2*(y*y+z*z), 2*(x*y-z*w), 2*(x*z+y*w)], [2*(x*y+z*w), 1-2*(x*x+z*z), 2*(y*z-x*w)], [2*(x*z-y*w), 2*(y*z+x*w), 1-2*(x*x+y*y)]])*np.array(d.get("scale", (1, 1, 1))); L[:3, 3] = d.get("translation", (0, 0, 0)); M = M@L
    if "mesh" in d:
        for p in g["meshes"][d["mesh"]]["primitives"]: P = acc(p["attributes"]["POSITION"])@M[:3, :3].T+M[:3, 3]; q = P[acc(p["indices"]).reshape(-1, 3)]; T.append(q); N.extend([d.get("name", "?")]*len(q))
    for c in d.get("children", ()): walk(c, M)
for i in g["scenes"][0]["nodes"]: walk(i, np.eye(4))
T = np.concatenate(T).astype(float); W, U = S["wheels"], S["suspension"]; R = W["radius"]; bad = False
for front in (True, False):
    half, track = (W.get("front_width", W["width"])/2, W.get("front_half_track", W["half_track"])) if front else (W["width"]/2, W["half_track"])
    z = W["front_z"] if front else W["rear_z"]; other = W["rear_z"] if front else W["front_z"]; share = (S["com"][2]-other)/(z-other); sag = S["mass_kg"]*9.81*share/2/U["front" if front else "rear"]["spring"]; up, down = U["travel"]-sag, sag
    for sd in (1, -1):
        c = np.array([sd*track, R, z]); near = np.where((np.abs(T.min(1)-c).min(1) < 9) & (T.min(1) < c+.62).all(1) & (T.max(1) > c-.62).all(1))[0]; P, own = [], []
        for i in near:
            a, p, q = T[i]; k = max(1, int(np.ceil(max(np.linalg.norm(p-a), np.linalg.norm(q-a), np.linalg.norm(q-p))/.009))); u, v = np.meshgrid(np.arange(k+1)/k, np.arange(k+1)/k); m = u+v <= 1+1e-9; P.append(a+u[m][:, None]*(p-a)+v[m][:, None]*(q-a)); own += [i]*int(m.sum())
        P = np.concatenate(P)-c; own = np.array(own); reach = np.hypot(R, half)+.12; m = (np.hypot(P[:, 0], P[:, 2]) < reach) & (np.abs(P[:, 1]) < R+up+.12); P, own = P[m], own[m]; best = (9, 0, 0, 0)
        for dy in np.linspace(-down, up, 7):
            for st in np.radians(np.linspace(-lock, lock, 17)) if front else (0.,):
                x = P[:, 0]*np.cos(st)-P[:, 2]*np.sin(st); w = P[:, 0]*np.sin(st)+P[:, 2]*np.cos(st); ax = np.abs(x)-half; ra = np.hypot(P[:, 1]-dy, w)-R
                d = np.where((ax > 0) & (ra > 0), np.hypot(ax, ra), np.maximum(ax, ra)); i = d.argmin()
                if d[i] < best[0]: best = (d[i], dy, np.degrees(st), own[i])
        t = T[best[3]].mean(0); bad |= best[0]*1000 < need
        print(f"{'front' if front else 'rear '} {'left ' if sd > 0 else 'right'}  smallest gap {best[0]*1000:6.1f} mm at travel {best[1]*1000:+.0f} mm (range {-down*1000:.0f} to {up*1000:+.0f}), steer {best[2]:+.0f} deg, part {N[best[3]]} near {np.round(t, 3)}")
print("FAIL" if bad else "ok"); sys.exit(bad)
