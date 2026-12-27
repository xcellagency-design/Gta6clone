"""Fit simple roofs to lidar points and locate trees.

  python -m tools.gis.measure_buildings data/geo/valley_stream/area.json POINTS.npz [--photo ORTHO.npz]

Input: the area's source extract and the points from fetch_lidar.py. Output, committed:
  source/roofs.json.gz  {"id/polygon": [part, ...]}, one part per roof section
      part = {p: ring in local metres, e: wall height, r: rise above it, s: flat|gable|hip, a: ridge bearing (deg),
              q, w: share of points within 0.35 m and 0.8 m of the fitted roof (q < 0.5 is an
              approximate fit: dormers or a tree overhead), n: point count, i: median laser return strength, c: roof reflectance (linear RGB) from the photo,
              g: grey reflectance inferred from i, flat roofs without a photo}
  source/trees.json.gz  [[x, z, height, crown radius], ...]

Heights are above the ground beside the building. They are fits to a 2014 aerial survey, not a site
survey: anything built, raised or felled since then is wrong. Buildings that the points do not explain
are left out, and the world builder falls back to its earlier estimate for them.
"""
import argparse, gzip, json, math, multiprocessing, sys
from pathlib import Path
import numpy as np, shapely
from scipy import ndimage as nd
from shapely import affinity
from shapely.geometry import Polygon, box
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.world_builder.build_area import Area
from tools.world_builder.geom import polys

TOL = .35; G = {}

class Points:
    """Points binned on an 8 m grid for quick look-up by rectangle."""
    def __init__(self, P, *extra):
        self.o = P[:, :2].min(0); ij = ((P[:, :2]-self.o)//8).astype(int); self.w = ij[:, 0].max()+1; self.hh = ij[:, 1].max()+1; k = ij[:, 1]*self.w+ij[:, 0]
        s = np.argsort(k, kind="stable"); self.P = P[s]; self.x = [e[s] for e in extra]; self.at = np.searchsorted(k[s], np.arange(self.w*self.hh+1))
    def within(self, g):
        x0, z0, x1, z1 = g.bounds; i0, i1 = (max(0, int((v-self.o[0])//8)) for v in (x0, x1)); out = []
        for j in range(max(0, int((z0-self.o[1])//8)), min(self.hh-1, int((z1-self.o[1])//8))+1): out.append(np.arange(self.at[j*self.w+i0], self.at[j*self.w+min(i1, self.w-1)+1]))
        k = np.concatenate(out) if out else np.zeros(0, int); return k[shapely.contains_xy(g, self.P[k, 0], self.P[k, 1])]

def fit(f, h):
    """Robust h = a + b f."""
    if f is None:
        a = np.median(h)
        for _ in range(4): w = 1/np.maximum(np.abs(h-a), .05)**1.5; a = (w*h).sum()/w.sum()
        return a, 0.
    A = np.column_stack([np.ones_like(f), f]); w = np.ones_like(h); c = (0., 0.)
    for _ in range(9):
        M = A.T*w
        try: c = np.linalg.solve(M@A+1e-6*np.eye(2), M@h)
        except np.linalg.LinAlgError: break
        w = 1/np.maximum(np.abs(h-A@c), .06)**1.5
    return c[0], c[1]

def best(u, v, h, bx):
    """Cheapest roof over a rectangle (u0,v0,u1,v1): (mean clipped error, shape, eave, rise, ridge along u?)."""
    u0, v0, u1, v1 = bx; du, dv = np.minimum(u-u0, u1-u), np.minimum(v-v0, v1-v); W, D = u1-u0, v1-v0; res = []
    for name, f, half, along, handicap in (("flat", None, 0, True, 0.), ("gable", dv, D/2, True, .012), ("gable", du, W/2, False, .012), ("hip", np.minimum(du, dv), min(W, D)/2, W >= D, .02)):
        a, b = fit(f, h); e = np.abs(h-a-(b*f if f is not None else 0)).clip(0, .7).mean()
        if f is not None and not (.12 < b < 1.9 and b*half > .35): continue
        if name == "hip" and max(W, D) < 1.1*min(W, D): handicap = .03
        res.append((e+handicap, name, a, b*half, along))
    return min(res)

def split(u, v, h, bx, depth=0):
    m = best(u, v, h, bx); u0, v0, u1, v1 = bx
    if depth > 3 or m[0] < .13 or len(h) < 26: return [(bx, m)]
    cand = None
    for ax, lo, hi, t in ((0, u0, u1, u), (1, v0, v1, v)):
        for c in np.arange(lo+2.4, hi-2.3, .8):
            k = t < c; n = k.sum()
            if n < 11 or len(h)-n < 11: continue
            A = (u0, v0, c, v1) if ax == 0 else (u0, v0, u1, c); B = (c, v0, u1, v1) if ax == 0 else (u0, c, u1, v1); a, b = best(u[k], v[k], h[k], A), best(u[~k], v[~k], h[~k], B); s = (a[0]*n+b[0]*(len(h)-n))/len(h)
            if cand is None or s < cand[0]: cand = (s, A, B, k)
    if cand is None or cand[0] > .68*m[0]: return [(bx, m)]
    _, A, B, k = cand; return split(u[k], v[k], h[k], A, depth+1)+split(u[~k], v[~k], h[~k], B, depth+1)

def ground_at(p):
    for d in (3, 8, 16):
        k = G["gnd"].within(p.buffer(d).difference(p.buffer(.4)))
        if len(k) > 12: return float(np.median(G["gnd"].P[k, 2]))

def measure(job):
    key, p = job; g = ground_at(p); inner = p.buffer(-.35)
    if g is None or inner.is_empty: return key, None, "no ground"
    k = G["pts"].within(inner)
    if len(k) < 12: return key, None, "few points"
    Q = G["pts"].P[k]; h = Q[:, 2]-g; last = G["pts"].x[0][k]; inten = G["pts"].x[1][k]; keep = last & (h > -1) & (h < 60); Q, h, inten = Q[keep], h[keep], inten[keep]
    if len(h) < 12 or np.median(h) < 1.6: return key, None, "nothing standing"
    mrr = p.minimum_rotated_rectangle
    if mrr.geom_type != "Polygon": return key, None, "sliver"
    c = np.asarray(mrr.exterior.coords); e = c[1]-c[0]; ang = math.atan2(e[1], e[0]); ca, sa = math.cos(ang), math.sin(ang); o = np.array(p.centroid.coords[0]); d = Q[:, :2]-o
    u, v = d[:, 0]*ca+d[:, 1]*sa, -d[:, 0]*sa+d[:, 1]*ca; L = np.asarray(affinity.rotate(p, -math.degrees(ang), origin=tuple(o)).exterior.coords)-o; up = h > 1.4
    secs = split(u[up], v[up], h[up], (*L.min(0), *L.max(0))); parts = []
    for bx, (err, name, a, rise, along) in secs:
        w = affinity.rotate(affinity.translate(box(*bx), *o), math.degrees(ang), origin=tuple(o)); kk = up & (u >= bx[0]) & (u <= bx[2]) & (v >= bx[1]) & (v <= bx[3]); uu, vv, hh = u[kk], v[kk], h[kk]
        f = np.minimum(vv-bx[1], bx[3]-vv) if name == "gable" and along else np.minimum(uu-bx[0], bx[2]-uu) if name == "gable" else np.minimum(np.minimum(vv-bx[1], bx[3]-vv), np.minimum(uu-bx[0], bx[2]-uu)); half = {"flat": 1, "gable": ((bx[3]-bx[1]) if along else (bx[2]-bx[0]))/2, "hip": min(bx[2]-bx[0], bx[3]-bx[1])/2}[name]
        er = np.abs(hh-a-rise*f/half*(name != "flat")); good, near = ((float((er < t).mean()) if len(hh) else 0.) for t in (TOL, .8))
        for q in polys(p.intersection(w)):
            if q.area < 5: continue
            parts.append({"p": [[round(float(x), 2), round(float(y), 2)] for x, y in q.exterior.coords[:-1]], "e": round(float(a), 2), "r": round(float(rise if name != "flat" else 0), 2), "s": name, "a": round((math.degrees(ang)+(0 if along else 90)) % 180, 1), "q": round(good, 2), "w": round(near, 2), "n": int(kk.sum()), "i": int(np.median(inten[kk]))})
    if not parts: return key, None, "sliver"
    n = sum(q["n"] for q in parts); q = sum(q["q"]*q["n"] for q in parts)/n
    wide = sum(q["w"]*q["n"] for q in parts)/n
    if min(x["e"] for x in parts) < 1.5 or n/p.area < .5: return key, None, "poor fit"
    if q >= .5: return key, parts, "ok"
    return (key, parts, "approximate") if wide >= .55 else (key, None, "poor fit")

def trees(P, ground, multi, A, solid):
    """Local maxima of the smoothed canopy, kept where most laser pulses split on the way through."""
    st = .5; x0, z0, x1, z1 = A.full; W, H = int((x1-x0)/st)+1, int((z1-z0)/st)+1; h = P[:, 2]-ground
    k = (h > 2.6) & (h < 32) & ~shapely.contains_xy(solid, P[:, 0], P[:, 1]) & (P[:, 0] > x0) & (P[:, 0] < x1) & (P[:, 1] > z0) & (P[:, 1] < z1); q, h, m = P[k], h[k], multi[k]; j, i = ((q[:, 0]-x0)/st).astype(int), ((q[:, 1]-z0)/st).astype(int)
    C = np.zeros((H, W)); np.maximum.at(C, (i, j), h); hit = (C > 0).astype(float); cnt = np.zeros((H, W)); np.add.at(cnt, (i, j), 1); mu = np.zeros((H, W)); np.add.at(mu, (i, j), m)
    fill = nd.gaussian_filter(hit, 1.6); S = nd.gaussian_filter(C, 1.6)/np.maximum(fill, .05)*np.clip(fill/.35, 0, 1); share = nd.uniform_filter(mu, 7)/np.maximum(nd.uniform_filter(cnt, 7), 1e-6)
    cn = nd.uniform_filter(hit, 7); mean = nd.uniform_filter(C, 7)/np.maximum(cn, 1e-6); rough = np.sqrt(np.maximum(nd.uniform_filter(C*C, 7)/np.maximum(cn, 1e-6)-mean**2, 0))
    peak = (S == nd.maximum_filter(S, 5)) & (S > 3.2) & (nd.uniform_filter(hit, 5) > .42) & ((share > .22) | (share > .08) & (rough > .9)); pi, pj = np.nonzero(peak); o = np.argsort(-S[pi, pj]); out = []; used = {}
    for a in o:
        x, z, t = x0+(pj[a]+.5)*st, z0+(pi[a]+.5)*st, S[pi[a], pj[a]]; r = 1.1+.16*t; c = (int(x//8), int(z//8))
        if any(math.hypot(x-u, z-w) < max(r, s)*1.25 for dx in (-1, 0, 1) for dz in (-1, 0, 1) for u, w, s in used.get((c[0]+dx, c[1]+dz), ())): continue
        used.setdefault(c, []).append((x, z, r)); out.append([x, z, t, r])
    T = np.array(out); lab = np.full((H, W), -1); from scipy.spatial import cKDTree
    ci, cj = np.nonzero(nd.binary_closing(hit > 0, iterations=1)); d, n = cKDTree(T[:, :2]).query(np.column_stack([x0+(cj+.5)*st, z0+(ci+.5)*st])); near = d < 7; area = np.bincount(n[near], minlength=len(T))*st*st; T[:, 3] = np.clip(np.sqrt(area/math.pi), .8, 7)
    jt, it = ((q[:, 0]-x0)/st).astype(int), ((q[:, 1]-z0)/st).astype(int); top = nd.maximum_filter(C, 5)[((T[:, 1]-z0)/st).astype(int), ((T[:, 0]-x0)/st).astype(int)]; T[:, 2] = np.minimum(top, T[:, 2]*1.35)
    return T[T[:, 3] > 1.0]

def main():
    ap = argparse.ArgumentParser(); ap.add_argument("area", type=Path); ap.add_argument("points"); ap.add_argument("--photo"); a = ap.parse_args()
    A = Area(a.area); d = np.load(a.points); P = d["p"].astype(float); cls, ret, nret = d["cls"], d["ret"], d["nret"]
    # The survey is on NAD83 and the outlines on WGS84; this shift is found by sliding the outlines over the points.
    P[:, :2] -= A.cfg["lidar"]["shift"]; g = np.isin(cls, (2, 18)); p = np.isin(cls, (1, 17)); G["gnd"] = Points(P[g]); G["pts"] = Points(P[p], (ret == nret)[p], d["inten"][p])
    raw = A.load("buildings"); jobs = []
    for b in raw:
        if b.get("is_underground") or b.get("class") == "roof": continue
        for i, q in enumerate(q for q in polys(b["g"]) if q.area >= 8): jobs.append((f"{b['id']}/{i}", q if q.is_valid else max(polys(q.buffer(0)), key=lambda t: t.area)))
    with multiprocessing.get_context("fork").Pool() as pool: R = pool.map(measure, jobs, chunksize=32)
    from collections import Counter
    why = Counter(r[2] for r in R); roofs = {k: v for k, v, _ in R if v}; print("buildings", len(jobs), dict(why)); allp = [q for v in roofs.values() for q in v]
    print("parts", len(allp), Counter(q["s"] for q in allp), "median within tolerance", np.median([q["q"] for q in allp]))
    if a.photo: colours(A, roofs, np.load(a.photo))
    from scipy.interpolate import NearestNDInterpolator
    st = 2.; x0, z0, x1, z1 = A.full; W, H = int((x1-x0)/st)+1, int((z1-z0)/st)+1; Q = P[g]; j, i = ((Q[:, 0]-x0)/st).astype(int).clip(0, W-1), ((Q[:, 1]-z0)/st).astype(int).clip(0, H-1); s, n = np.zeros((H, W)), np.zeros((H, W)); np.add.at(s, (i, j), Q[:, 2]); np.add.at(n, (i, j), 1)
    ii = nd.distance_transform_edt(n == 0, return_distances=False, return_indices=True); E = (s/np.maximum(n, 1))[tuple(ii)]; V = P[p]; gr = E[((V[:, 1]-z0)/st).astype(int).clip(0, H-1), ((V[:, 0]-x0)/st).astype(int).clip(0, W-1)]
    solid = shapely.union_all([q.buffer(.9) for _, q in jobs]); shapely.prepare(solid); T = trees(V, gr, (nret > 1)[p], A, solid); print("trees", len(T), "height pct", np.percentile(T[:, 2], [5, 50, 95]).round(1), "crown pct", np.percentile(T[:, 3], [5, 50, 95]).round(1))
    for name, obj in (("roofs", roofs), ("trees", [[round(float(v), 2) for v in t] for t in T])):
        with gzip.GzipFile(A.dir/"source"/f"{name}.json.gz", "wb", mtime=0) as f: f.write(json.dumps(obj, separators=(",", ":")).encode())

ASPHALT = .095  # reflectance given to the photo's own road surface; sets the photo's exposure and white balance

def slope_gain(r, sun):
    """How much brighter the sunnier slope of a roof is lit than level ground: 80 % sun, 20 % sky."""
    if r["s"] == "flat": return 1.
    P = np.array(r["p"])-np.mean(r["p"], 0); t = math.radians(r["a"]); across = np.array([-math.sin(t), math.cos(t)]); half = max(1., np.ptp(P@across)/2); m = r["r"]/half; n = np.array([across[0]*m, 1, across[1]*m])/math.hypot(1, m); f = np.array([-n[0], n[1], -n[2]])
    return .2+.8*max(n@sun, f@sun)/sun[1]

def colours(A, roofs, photo):
    """Median photo colour of the sunlit half of each roof, leaving out pixels with leaves over them. The photo is a
    mosaic of strips with different casts, so each roof is scaled by the road surface nearest to it. Bluish casts
    are mostly skylight on pale roofs, so they are pulled towards grey."""
    from scipy.spatial import cKDTree
    from tools.gis.measure_ground import align
    I, (x0, z0, st) = photo["rgb"].astype(float), photo["at"]; H, W = I.shape[:2]; k = 0; lin = lambda v: np.where(v <= .04045, v/12.92, ((v+.055)/1.055)**2.4); road, at = [], []; az, el = np.radians(photo["sun"]); sun = np.array([math.sin(az)*math.cos(el), math.sin(el), -math.cos(az)*math.cos(el)])
    dx, dz = align(I, x0, z0, st, [q for b in A.load("buildings") for q in polys(b["g"])]); x0, z0 = x0-dx, z0-dz; leaf = (I[..., 3]-I[..., 0])/(I[..., 3]+I[..., 0]+1)
    for e in A.load("segments"):
        if e.get("class") not in ("residential", "secondary", "tertiary", "primary", "trunk"): continue
        for t in np.arange(12, e["g"].length-12, 4):
            q = e["g"].interpolate(t); j, i = int((q.x-x0)/st), int((q.y-z0)/st)
            if 0 <= i < H and 0 <= j < W and I[i, j, :3].any(): road.append(I[i, j, :3]); at.append((q.x, q.y))
    road = np.array(road); tree = cKDTree(at); veg = np.quantile([leaf[int((z-z0)/st), int((x-x0)/st)] for x, z in at], .8)+.06; print("photo shift", (dx, dz), "asphalt", np.median(road, 0), "from", len(road), "samples; leaves above", round(float(veg), 2))
    for v in roofs.values():
        for r in v:
            p = Polygon(r["p"]).buffer(-1.0); a, b, c, d = p.bounds if not p.is_empty else (0, 0, 0, 0); X, Z = np.meshgrid(np.arange(a, c, st), np.arange(b, d, st)); m = shapely.contains_xy(p, X, Z); j, i = ((X[m]-x0)/st).astype(int), ((Z[m]-z0)/st).astype(int); ok = (i >= 0) & (j >= 0) & (i < H) & (j < W); i, j = i[ok], j[ok]; q = I[i, j, :3][leaf[i, j] < veg]
            if len(q) < max(14, .35*len(i)): continue
            gain = ASPHALT/lin(np.median(road[tree.query(np.mean(r["p"], 0), 250)[1]], 0)/255.)
            q = q[q.sum(1) >= np.median(q.sum(1))]; c = lin(np.median(q, 0)/255.)*gain/slope_gain(r, sun); c += (c.mean()-c)*(.75 if c[2] > c[0] else .25); r["c"] = [round(float(t), 3) for t in np.clip(c, .015, .7)]; k += 1
    print("roof sections with a photo colour", k, "of", sum(map(len, roofs.values())))
    flat = [r for v in roofs.values() for r in v if r["s"] == "flat"]; X = np.array([(math.log(r["i"]+1), math.log(np.mean(r["c"]))) for r in flat if "c" in r]); m, c = np.polyfit(X[:, 0], X[:, 1], 1); print("flat roofs: brightness from laser return, correlation %.2f on %d" % (np.corrcoef(X.T)[0, 1], len(X)))
    for r in flat:
        if "c" not in r: r["g"] = round(float(np.clip(math.exp(c+m*math.log(r["i"]+1)), .03, .55)), 3)

if __name__ == "__main__": main()
