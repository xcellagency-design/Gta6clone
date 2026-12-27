#!/usr/bin/env python3
"""Offline world builder: committed source extract -> streamable cells.

  python -m tools.world_builder.build_area data/geo/<area>/area.json [--cell 128] [--out DIR]

Deterministic: same source + seed -> byte-identical cells. Every random draw
comes from a generator seeded by the feature's own id, so editing one feature
does not reshuffle the rest of the neighbourhood.
"""
import argparse, gzip, hashlib, json, math, multiprocessing, time
from collections import Counter, defaultdict
from pathlib import Path
import numpy as np, shapely
from shapely import affinity
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box, shape
from shapely.ops import substring
from shapely.strtree import STRtree
from . import buildings as B, kit, shops
from .cellfile import CellWriter
from .geom import TILE, Quads, Terrain, lines, polys, surface

KERB = 0.12
# Overture carries no carriageway width here. These are DOCUMENTED ESTIMATES by class, not measurements.
#            width lanes(two-way total) speed_mph side     lights_m
ROAD = {"trunk": (14.0, 4, 45, "paved", 38), "primary": (14.6, 4, 35, "paved", 34), "secondary": (12.4, 2, 30, "paved", 34),
        "tertiary": (10.8, 2, 30, "verge", 38), "residential": (9.4, 2, 25, "verge", 42), "unclassified": (9.0, 2, 25, "verge", 42),
        "living_street": (7, 2, 15, "verge", 42), "service": (6.2, 2, 10, None, 0), "unknown": (6.0, 2, 10, None, 0), "track": (4, 1, 10, None, 0)}
MAIN = ("trunk", "primary", "secondary", "tertiary", "residential", "unclassified", "living_street")
LAYERS = ("road", "park", "curb", "walk", "drive", "grass", "water", "white", "yellow")

def rng_for(*k): return np.random.default_rng(int.from_bytes(hashlib.blake2b("|".join(map(str, k)).encode(), digest_size=8).digest(), "little"))

_one = None
def _call(c): return _one(c)

class Area:
    def __init__(self, area_file):
        self.dir = area_file.parent; self.cfg = json.loads(area_file.read_text()); self.seed = self.cfg["seed"]
        if self.cfg.get("crs") == "local":
            self.fwd = lambda x, y: (np.asarray(x), np.asarray(y)); self.bbox = tuple(self.cfg["bbox_local"]); m = self.cfg["margin_m"]
        else:
            from pyproj import Transformer
            w, s, e, n = self.cfg["bbox_wgs84"]; self.lon0, self.lat0 = (w+e)/2, (s+n)/2
            tr = Transformer.from_crs(4326, f"+proj=tmerc +lat_0={self.lat0} +lon_0={self.lon0} +k=1 +x_0=0 +y_0=0 +ellps=GRS80 +units=m", always_xy=True)
            def f(x, y):
                X, Y = tr.transform(x, y); return X, -np.asarray(Y)
            self.fwd = f; self.tr = tr
            a, b = f(w, n), f(e, s); self.bbox = (float(a[0]), float(a[1]), float(b[0]), float(b[1])); m = self.cfg["fetch_margin_deg"] * 80000
        x0, z0, x1, z1 = self.bbox; self.full = (x0-m, z0-m, x1+m, z1+m)
    def load(self, n):
        p = self.dir / "source" / f"{n}.json.gz"
        if not p.exists(): return []
        out = json.load(gzip.open(p))
        for r in out: r["g"] = shapely.transform(shape(r["geometry"]), lambda c: np.column_stack(self.fwd(c[:, 0], c[:, 1])))
        return out

    def extra(self, n):
        """A table derived from open survey data (tools/gis/measure_buildings.py); None where an area has none."""
        p = self.dir / "source" / f"{n}.json.gz"; return json.load(gzip.open(p)) if p.exists() else None

def make_terrain(A, rails):
    d = np.load(A.dir / "source" / "dem.npz"); z = d["z"].astype(float)
    x0 = math.floor(A.full[0]/TILE)*TILE - 32*TILE; z0 = math.floor(A.full[1]/TILE)*TILE - 32*TILE
    nx = int((A.full[2]-A.full[0])/TILE) + 66; nz = int((A.full[3]-A.full[1])/TILE) + 66
    X, Z = np.meshgrid(x0 + np.arange(nx)*TILE, z0 + np.arange(nz)*TILE)
    if A.cfg.get("crs") == "local": lon, lat = X, Z
    else: lon, lat = A.tr.transform(X, -Z, direction="INVERSE")
    t = d["transform"]; c = np.clip((lon - t[2])/t[0] - .5, 0, z.shape[1]-1.001); r = np.clip((lat - t[5])/t[4] - .5, 0, z.shape[0]-1.001)
    i = c.astype(int); j = r.astype(int); a = c-i; b = r-j
    g = (z[j, i]*(1-a)+z[j, i+1]*a)*(1-b) + (z[j+1, i]*(1-a)+z[j+1, i+1]*a)*b
    if rails:  # remove the railway embankment so streets pass under the viaduct at street level
        bad = shapely.contains_xy(shapely.union_all([q.buffer(30) for q in rails]), X, Z); w = np.where(bad, 0., 1.); f = g*w
        for _ in range(400):
            s = lambda q: np.pad(q, 1, mode="edge"); S = lambda q: s(q)[:-2, 1:-1]+s(q)[2:, 1:-1]+s(q)[1:-1, :-2]+s(q)[1:-1, 2:]
            avg = S(g)/4; g = np.where(bad, avg, g)
    k = np.array([1, 2, 1])/4
    for _ in range(A.cfg.get("terrain_smooth", 2)):
        g = np.apply_along_axis(lambda q: np.convolve(np.pad(q, 1, mode="edge"), k, "valid"), 0, g); g = np.apply_along_axis(lambda q: np.convolve(np.pad(q, 1, mode="edge"), k, "valid"), 1, g)
    return Terrain(x0, z0, g)

TREES = ((9.12, 3.1), (11.62, 3.7), (7.15, 2.75), (9.31, 2.25))  # height and crown radius of assets/props/tree0-3.glb

def surveyed_trees(rows, r, hard, BU):
    """Trees found by the aerial survey: real position, height and crown. A trunk that would stand on asphalt or in a wall
    (the crown leans over it) moves to the nearest free ground within 3 m, or is dropped."""
    out = []
    for x, z, h, crown in rows:
        for d, a in [(0, 0)]+[(d, k*math.pi/4) for d in (.8, 1.6, 2.4, 3.) for k in range(8)]:
            u, w = x+d*math.cos(a), z+d*math.sin(a)
            if not shapely.contains_xy(hard, u, w): break
        else: continue
        v = min(range(4), key=lambda k: abs(math.log(TREES[k][1]/TREES[k][0]*h/crown))+.12*r.random()); out.append((u, w, r.random()*6.28, min(2.1, max(.4, h/TREES[v][0])), v, "raise"))
    return out

def graph(segs, A):
    """Nodes at shared connectors, edges between them, geometry in local metres."""
    use = Counter(c["connector_id"] for s in segs for c in s["connectors"]); nodes, nid, edges = [], {}, []
    def node(cid, p):
        if cid not in nid: nid[cid] = len(nodes); nodes.append([round(p.x, 2), round(p.y, 2)])
        return nid[cid]
    for s in segs:
        cs = sorted(s["connectors"], key=lambda c: c["at"]); g = s["g"]
        cs = [c for i, c in enumerate(cs) if i in (0, len(cs)-1) or use[c["connector_id"]] > 1]
        ow = any(a.get("access_type") == "denied" and a.get("when", {}).get("heading") == "backward" and "mode" not in a["when"] for a in s.get("access_restrictions", []))
        for a, b in zip(cs[:-1], cs[1:]):
            p = substring(g, a["at"], b["at"], normalized=True)
            if p.geom_type != "LineString" or p.length < .5: continue
            w, ln, mph, *_ = ROAD[s["class"]]
            if s.get("subclass") == "driveway": w, ln = 3.4, 1
            elif s.get("subclass") == "parking_aisle": w = 6.4
            elif s.get("subclass") == "alley": w, ln = 4.4, 1
            elif ow and s["class"] == "trunk": w, ln = 11.4, 3
            elif ow and s["class"] in MAIN: w, ln = max(7.4, w*.72), max(1, ln//2 + 1)
            if s.get("subclass") == "link" : w, ln = 6.0, 1
            edges.append({"a": node(a["connector_id"], Point(p.coords[0])), "b": node(b["connector_id"], Point(p.coords[-1])), "g": p, "w": w, "lanes": ln, "oneway": ow,
                          "cls": s["class"], "sub": s.get("subclass"), "name": s.get("names", {}).get("primary", ""), "mph": mph, "id": s["id"]})
    return nodes, edges

def offset_pt(g, d, off):
    """Point at distance d along g, shifted `off` metres to the RIGHT of travel, plus travel heading."""
    d = min(max(d, 0), g.length); p = g.interpolate(d); a = g.interpolate(max(0, d-.5)); b = g.interpolate(min(g.length, d+.5)); dx, dz = b.x-a.x, b.y-a.y; L = math.hypot(dx, dz) or 1; dx /= L; dz /= L
    return p.x - dz*off, p.y + dx*off, math.atan2(dx, dz), (dx, dz)

def build(area_file, cell=None, out=None, quiet=False):
    t0 = time.time(); A = Area(area_file); cell = cell or A.cfg["cell_size_m"]; out = out or Path("data/world")/A.cfg["id"]; out.mkdir(parents=True, exist_ok=True)
    for f in out.glob("*"): f.unlink()
    log = (lambda *a: None) if quiet else (lambda *a: print(f"[{time.time()-t0:5.1f}s]", *a, flush=True)); rep = {"area": A.cfg["id"], "cell_size_m": cell}
    fullbox = box(*A.full); allseg = A.load("segments")
    rails = [r for r in (s["g"].intersection(fullbox) for s in allseg if s["subtype"] == "rail") if not r.is_empty]; rails = [l for r in rails for l in lines(r)]
    T = make_terrain(A, rails); log("terrain", T.g.shape, "%.2f..%.2f m" % (T.g.min(), T.g.max()))
    segs = [s for s in allseg if s["subtype"] == "road" and s.get("class") in ROAD]
    nodes, edges = graph(segs, A); main = [e for e in edges if e["cls"] in MAIN]
    log(len(nodes), "nodes", len(edges), "edges")
    deg = Counter(); halfw = defaultdict(float)
    for e in main:
        for n in (e["a"], e["b"]): deg[n] += 1; halfw[n] = max(halfw[n], e["w"]/2)
    junction = {n for n, d in deg.items() if d >= 3}
    infra = A.load("infrastructure"); land = A.load("land_use"); water = A.load("water"); prow = A.load("places"); places = [p["g"] for p in prow]; trade = [shops.sign_for((p.get("categories") or {}).get("primary"), int(hashlib.blake2b(p["id"].encode(), digest_size=2).hexdigest(), 16)) for p in prow]
    # ---- buildings
    bl = []; raw = A.load("buildings"); fits = A.extra("roofs") or {}
    for b in raw:
        if b.get("is_underground") or b.get("class") == "roof": continue
        for i, p in enumerate(p for p in polys(b["g"]) if p.area >= 8):
            f = fits.get(f"{b['id']}/{i}", []); secs = [(p.buffer(0), f[0])] if len(f) == 1 else [(Polygon(q["p"]).buffer(0).intersection(p.buffer(0)), q) for q in f]; big = max((q.area for q, _ in secs), default=0)
            for q, fit in secs: bl += [(g, {**b, "fit": fit, "whole": p, "lead": q.area == big}) for g in polys(q)]   # one entry per measured roof section
            if not secs: bl += [(q, {**b, "whole": p, "lead": True}) for q in polys(p.buffer(0) if not p.is_valid else p)]
    road_simple = shapely.union_all([e["g"].buffer(e["w"]/2, cap_style="flat") for e in main]); shapely.prepare(road_simple)
    n0 = len(bl); bl = [(p, b) for p, b in bl if not road_simple.intersects(b["whole"]) or b["whole"].buffer(0).intersection(road_simple).area < .02*b["whole"].area]; rep["building_sections_dropped_overlapping_road"] = n0-len(bl)
    bp = [p for p, _ in bl]; btree = STRtree(bp); known = np.array([np.nan if b.get("class") == "garage" else b["fit"]["e"]+b["fit"]["r"] if "fit" in b else b.get("height", np.nan) for _, b in bl])
    mtree = STRtree([e["g"] for e in main]); ptree = STRtree(places) if places else None; info = []; prov = Counter(); styles = Counter(); sib = defaultdict(list)
    for _, b in bl:
        if "fit" in b: sib[id(b["whole"])].append(b["fit"])
    fits_of = lambda b: sib.get(id(b["whole"]), [])
    for k, (p, b) in enumerate(bl):
        r = rng_for(A.seed, b["id"]); near = btree.query(p.centroid.buffer(70)); nh = known[near]; nh = nh[~np.isnan(nh)]
        if b.get("class") == "garage": nh = np.array([3.4])
        fit = b.get("fit"); h, src = B.height_of(b, nh, r, fit); w = b["whole"]; prov[src] += b["lead"]; np_ = 0 if ptree is None else len(ptree.query(w.buffer(4), predicate="intersects"))
        ei = mtree.nearest(p.centroid) if main else 0; e = main[ei]; lead = max(fits_of(b), key=lambda f: f["n"], default=None); st = B.classify(w, b, lead["e"]+lead["r"] if lead else h, np_, w.distance(e["g"])-e["w"]/2, e["cls"], r, lead and lead["s"] != "flat"); styles[B.STYLE_NAMES[st]] += b["lead"]
        info.append({"h": max(2.4, min(h, 60)), "src": src, "style": st, "edge": ei, "seed": int(r.integers(0, 255)), "fit": fit, "lead": b["lead"], "roof": (fit.get("c") or ([fit["g"]]*3 if "g" in fit else None)) if fit else None})
    rep["buildings"] = sum(b["lead"] for _, b in bl); rep["building_sections"] = len(bl); rep["roof_shapes"] = dict(Counter(i["fit"]["s"] if i["fit"] else "unmeasured" for i in info)); rep["roof_sections_coloured"] = {"photo": sum(1 for i in info if i["fit"] and "c" in i["fit"]), "laser_return": sum(1 for i in info if i["fit"] and "g" in i["fit"])}; rep["height_provenance"] = dict(prov); rep["styles"] = dict(styles); log("buildings", len(bl), dict(prov))
    BU = shapely.union_all(bp)
    # ---- ground regions
    ROADP = shapely.union_all([e["g"].buffer(e["w"]/2, cap_style="round") for e in main]).buffer(4.0).buffer(-4.0)
    SERV = shapely.union_all([q for e in edges if e["cls"] not in MAIN for q in (e["g"].buffer(e["w"]/2, cap_style="flat"), Point(e["g"].coords[0]).buffer(.6, quad_segs=2), Point(e["g"].coords[-1]).buffer(.6, quad_segs=2))])   # a little paving past each end
    lots = [i["g"] for i in infra if i.get("class") == "parking" and i["g"].geom_type in ("Polygon", "MultiPolygon")]
    aisles = [e for e in edges if e["sub"] == "parking_aisle"]
    PARK = shapely.union_all([g.buffer(.4) for g in lots] + [e["g"].buffer(8.4, cap_style="flat") for e in aisles] + [SERV]).difference(BU.buffer(.6)).difference(ROADP).buffer(-.3).buffer(.3)
    seen, stalls = A.extra("ground"), []; YARD = Polygon()
    if seen:  # car parks, yards and forecourts found in the aerial photos (tools/gis/measure_ground.py), kept behind the pavement
        front = shapely.union_all([e["g"].buffer(e["w"]/2+3.8) for e in main]+[q.buffer(9) for q in rails]); solid = BU.buffer(.6); clip = lambda k: shapely.union_all([Polygon(o[1], o[2:]).buffer(0) for o in seen if o[0] == k]).difference(front).difference(solid).difference(PARK).buffer(-1, join_style="mitre").buffer(1, join_style="mitre", mitre_limit=2).simplify(.9).buffer(0).difference(solid)
        big = [q for q in polys(clip("asphalt")) if q.area > 150]; small = [q for q in polys(clip("asphalt")) if 40 < q.area <= 150]; YARD = shapely.union_all(small+[q for q in polys(clip("paved")) if q.area > 40])
        near = shapely.union_all([e["g"].buffer(12) for e in aisles] or [Polygon()])
        for q in big:  # lines down the middle of each pair of stall rows, along the lot's long side
            if q.area < 350: continue
            c = np.array(q.minimum_rotated_rectangle.exterior.coords[:4]); a, b = c[1]-c[0], c[2]-c[1]; a, b = (a, b) if np.hypot(*a) >= np.hypot(*b) else (b, a); wide = np.hypot(*b); n = max(1, round((wide-1)/17)) if wide > 11 else 0; mid = c.mean(0)
            for k in range(n): o = mid+b*((k+.5)/n-.5); stalls += [g for g in lines(LineString([o-a/2, o+a/2]).intersection(q.buffer(-1)).difference(near)) if g.length > 6]
        PARK = shapely.union_all([PARK]+big).buffer(.3, join_style="mitre").buffer(-.3, join_style="mitre").difference(BU.buffer(.6)).difference(ROADP); rep["ground_from_photo_m2"] = {"asphalt_lots": round(sum(q.area for q in big)), "yards": round(YARD.area)}
    ASPH = shapely.union_all([ROADP, PARK]).buffer(.05).buffer(-.05)
    paved_e = [e for e in main if ROAD[e["cls"]][3] == "paved"]; verge_e = [e for e in main if ROAD[e["cls"]][3] == "verge"]
    WALK = shapely.union_all([e["g"].buffer(e["w"]/2+3.4) for e in paved_e] + [e["g"].buffer(e["w"]/2+3.0).difference(e["g"].buffer(e["w"]/2+1.6)) for e in verge_e])
    comm = [p.buffer(5) for p, i in zip(bp, info) if i["style"] in (B.MIXED_BRICK, B.STRIP, B.OFFICE, B.APARTMENT)]; WALK = shapely.union_all([WALK] + comm)
    # driveways: garage (or house side) to nearest residential kerb
    drv = []; ver_tree = STRtree([e["g"] for e in verge_e]) if verge_e else None
    houses = shapely.union_all([p for p, i in zip(bp, info) if i["style"] != B.GARAGE])
    if ver_tree is not None:
        for p, i in zip(bp, info):
            if i["style"] != B.GARAGE or p.area > 90: continue
            e = verge_e[ver_tree.nearest(p.centroid)]; c = p.centroid; q = e["g"].interpolate(e["g"].project(c)); L = LineString([c, q])
            if L.length > 48 or L.length < 7: continue
            s = L.buffer(1.45, cap_style="flat")
            if s.intersection(houses).area > .12*s.area: continue
            drv.append(s)
    DRIVE = shapely.union_all(drv+[YARD])
    WAT = shapely.union_all([w["g"] for w in water if w["g"].geom_type in ("Polygon", "MultiPolygon") and w.get("class") != "swimming_pool"] or [Polygon()])
    CURB = ASPH.buffer(.16, join_style="mitre").difference(ASPH).difference(BU)
    R = {"road": ROADP, "park": PARK, "curb": CURB}
    used = shapely.union_all([ASPH, CURB, BU]); R["water"] = WAT.difference(used); used = shapely.union_all([used, R["water"]])
    R["drive"] = DRIVE.difference(used); used = shapely.union_all([used, R["drive"]]); R["walk"] = WALK.difference(used); used = shapely.union_all([used, R["walk"]])
    R["grass"] = fullbox.difference(used); log("ground regions")
    # ---- markings
    white, yellow = [], []; signals = [i["g"].centroid for i in infra if i.get("class") == "traffic_signals"]; stops = [i["g"].centroid for i in infra if i.get("class") == "stop"]
    sig_nodes = set()
    for p in signals:
        c = [(math.hypot(nodes[n][0]-p.x, nodes[n][1]-p.y), n) for n in junction]
        if c and min(c)[0] < 32: sig_nodes.add(min(c)[1])
    Z = {n: Point(nodes[n]).buffer(halfw[n]+2.2) for n in junction}; zone = shapely.union_all(list(Z.values())) if Z else Polygon(); props = defaultdict(list); approaches = []
    def dashed(g, off, w, on, gap, clip):
        o = g.offset_curve(-off) if off else g
        if o.is_empty: return []
        res = []
        for l in lines(o.difference(clip)):
            d = 0.0
            while d < l.length: res.append(substring(l, d, min(l.length, d+on)).buffer(w/2, cap_style="flat")); d += on+gap
        return res
    def solid(g, off, w, clip):
        o = g.offset_curve(-off) if off else g
        return [l.buffer(w/2, cap_style="flat") for l in lines(o.difference(clip))]
    for e in main:
        g, w, c = e["g"], e["w"], e["cls"]
        if not e["oneway"] and c in ("primary", "secondary", "tertiary", "trunk"): yellow += solid(g, .16, .11, zone) + solid(g, -.16, .11, zone)
        if e["oneway"] and e["lanes"] > 1:
            lw = (w-1.2)/e["lanes"]
            for k in range(1, e["lanes"]): white += dashed(g, -w/2+.6+k*lw, .12, 3, 9, zone)
            white += solid(g, w/2-.5, .12, zone); yellow += solid(g, -w/2+.5, .12, zone)
        elif c in ("primary", "trunk"): white += dashed(g, 3.6, .12, 3, 9, zone) + dashed(g, -3.6, .12, 3, 9, zone)
        elif c == "secondary": white += solid(g, 3.75, .1, zone) + solid(g, -3.75, .1, zone)
        for end, n in (("b", e["b"]), ("a", e["a"])):
            if n not in junction or (e["oneway"] and end == "a") or g.length < 16: continue
            gg = g if end == "b" else g.reverse(); r = halfw[n]+2.2; d = gg.length - r
            if d < 6: continue
            signal = n in sig_nodes; q = Point(offset_pt(gg, d, w/2)[:2]); stop = (not signal) and any(q.distance(s) < 13 for s in stops)
            if signal or stop:
                back = 5.2 if signal else 1.2; x, z, yaw, t = offset_pt(gg, d-back, 0); lo, hi = (-w/2+.4, w/2-.4) if e["oneway"] else (.3, w/2-.4)
                white.append(LineString([(x-t[1]*lo, z+t[0]*lo), (x-t[1]*hi, z+t[0]*hi)]).buffer(.22, cap_style="flat")); approaches.append((n, e, gg, d-back, signal)); e.setdefault("ctl", [0, 0])[end == "b"] = 2 if signal else 1
                if signal:
                    x, z, yaw, t = offset_pt(gg, d-2.2, 0); k = -w/2+.6
                    while k < w/2-.5:
                        px, pz = x-t[1]*k, z+t[0]*k; white.append(LineString([(px-t[0]*1.5, pz-t[1]*1.5), (px+t[0]*1.5, pz+t[1]*1.5)]).buffer(.24, cap_style="flat")); k += 1.1
    lotmask = PARK.buffer(-.3); shapely.prepare(lotmask); prng = rng_for(A.seed, "lots")
    keep = shapely.union_all([ROADP.buffer(1), SERV.buffer(-1.0)])
    for g in [e["g"] for e in aisles]+stalls:
        d = 1.6
        while d < g.length-1.2:
            for sd in (1, -1):
                x, z, yaw, t = offset_pt(g, d, 0); nx, nz = -t[1]*sd, t[0]*sd; s = LineString([(x+nx*3.3, z+nz*3.3), (x+nx*8.1, z+nz*8.1)])
                if lotmask.contains(s): white.append(s.buffer(.05, cap_style="flat"))
                cx, cz = x+nx*5.7+t[0]*1.35, z+nz*5.7+t[1]*1.35; car = box(-1, -2.4, 1, 2.4); yc = math.atan2(nx, nz) + (math.pi if prng.random() < .3 else 0)
                fp = affinity.translate(affinity.rotate(car, -yc, origin=(0, 0), use_radians=True), cx, cz)
                if prng.random() < A.cfg.get("lot_fill", .22) and lotmask.contains(fp) and not keep.intersects(fp): props["car"].append((cx, cz, yc, 1, int(prng.integers(0, 64)), "park"))
            d += 2.7
    MARKR = shapely.union_all([ROADP, PARK]); R["white"] = shapely.union_all(white).intersection(MARKR) if white else Polygon(); R["yellow"] = shapely.union_all(yellow).intersection(ROADP) if yellow else Polygon(); log("markings", len(white), len(yellow))
    # ---- props
    blocked = shapely.union_all([ASPH.buffer(.5), BU.buffer(1.6), R["drive"].buffer(.6), WAT.buffer(1)] + [q.buffer(8) for q in rails]); shapely.prepare(blocked); hard = shapely.union_all([ASPH.buffer(.15), BU.buffer(.3)]); shapely.prepare(hard); carblock = shapely.union_all([zone.buffer(5), R["drive"].buffer(1.2)] + [Point(p.x, p.y).buffer(5) for p in stops]); shapely.prepare(carblock)
    lane_tree = STRtree([e["g"] for e in edges])   # a car at the kerb of a tight bend or beside an alley mouth must not stand in the way
    wires = []; survey = A.extra("trees")
    for e in main:
        g, w = e["g"], e["w"]; r = rng_for(A.seed, "street", e["id"], round(g.coords[0][0], 1)); step = ROAD[e["cls"]][4]; paved = ROAD[e["cls"]][3] == "paved"; off = w/2 + (.75 if paved else .8); d = step*.35 + r.random()*4; side = 1 if r.random() < .5 else -1; prev = None; k = 0
        while d < g.length-3:
            x, z, yaw, t = offset_pt(g, d, off*side); px, pz = x, z
            ok = not hard.contains(Point(x, z)) and not shapely.contains_xy(SERV, x, z)
            if ok:
                face = yaw - math.pi/2*side  # arm points over the road
                if paved: props["lamp"].append((x, z, face, 1, 0, "raise")); side = -side
                else:
                    props["pole_lamp" if k % 2 == 0 else "pole"].append((x, z, face, 1, 0, "raise"))
                    if prev and math.hypot(x-prev[0], z-prev[1]) < 60: wires.append((prev[0], prev[1], x, z, yaw))
                    prev = (x, z)
            k += 1; d += step
        if not paved and survey is None:
            for sd in (1, -1):
                d = 4 + r.random()*8
                while d < g.length-4:
                    x, z, yaw, t = offset_pt(g, d, (w/2+.85)*sd)
                    if r.random() < .5 and not shapely.contains_xy(hard, x, z) and not R["drive"].distance(Point(x, z)) < .8 and all(math.hypot(x-q[0], z-q[1]) > 3.5 for q in props["pole"][-12:]+props["pole_lamp"][-12:]):
                        props["tree"].append((x, z, r.random()*6.28, .75+.55*r.random(), int(r.integers(0, 4)), "raise"))
                    d += 9 + r.random()*8
        if e["cls"] in ("residential", "tertiary", "secondary") and not e["oneway"] or e["cls"] == "residential":
            for sd in (1, -1):
                d = 9 + r.random()*6
                while d < g.length-9:
                    x, z, yaw, t = offset_pt(g, d, (w/2-1.15)*sd); fp = LineString([(x-t[0]*2.6, z-t[1]*2.6), (x+t[0]*2.6, z+t[1]*2.6)])
                    if r.random() < (.34 if e["cls"] == "residential" else .22) and not carblock.intersects(fp) and not PARK.intersects(fp) and lane_tree.query_nearest(fp, return_distance=True)[1][0] > 2.0: props["car"].append((x, z, yaw + (0 if sd == 1 or e["oneway"] else math.pi), 1, int(r.integers(0, 64)), "road"))
                    d += 6.4 + r.random()*3
    for n, e, gg, d, signal in approaches:
        w = e["w"]; x, z, yaw, t = offset_pt(gg, d+(4.4 if signal else .3), w/2+.9)
        # group 0/1 by approach axis so crossing directions alternate
        if signal: a = gg.coords; grp = 0 if abs(t[1]) >= abs(t[0]) else 1; props["signal"].append((x, z, yaw, w/2, grp + 2*(n % 32), "raise"))
        else: props["stop"].append((x, z, yaw, 1, 0, "raise"))
    for i in infra:
        k = {"fire_hydrant": "hydrant", "bus_stop": "bus_stop", "bench": "bench", "post_box": "mailbox"}.get(i.get("class")); p = i["g"].centroid
        if not k or not main: continue
        e = main[mtree.nearest(p)]; d = e["g"].project(p); q = e["g"].interpolate(d); sd = 1 if ((p.x-q.x)*-(offset_pt(e["g"], d, 0)[3][1]) + (p.y-q.y)*offset_pt(e["g"], d, 0)[3][0]) > 0 else -1
        x, z, yaw, _ = offset_pt(e["g"], d, sd*(e["w"]/2+.7))
        if not shapely.contains_xy(hard, x, z): props[k].append((x, z, yaw - math.pi/2*sd, 1, 0, "raise"))
    r = rng_for(A.seed, "trees"); parks = [l["g"] for l in land if l.get("class") in ("park", "state_park", "recreation_ground", "grass")]; pk = shapely.union_all(parks) if parks else Polygon(); shapely.prepare(pk); pitch = shapely.union_all([l["g"] for l in land if l.get("class") in ("pitch", "track")] or [Polygon()]); shapely.prepare(pitch)
    if survey is not None: props["tree"] = surveyed_trees(survey, r, hard, BU)
    x0, z0, x1, z1 = A.full; N = 0 if survey is not None else int((x1-x0)*(z1-z0)/90*A.cfg.get("tree_density", 1)); X = x0 + r.random(N)*(x1-x0); Zs = z0 + r.random(N)*(z1-z0); g_ok = shapely.contains_xy(R["grass"], X, Zs) & ~shapely.contains_xy(blocked, X, Zs) & ~shapely.contains_xy(pitch, X, Zs); inpk = shapely.contains_xy(pk, X, Zs); pr = r.random(N)
    for x, z, a, u in zip(X[g_ok], Zs[g_ok], inpk[g_ok], pr[g_ok]):
        if u < (.75 if a else .32): props["tree"].append((x, z, u*40, .7+.7*((u*997) % 1), int(u*4001) % 4, "raise"))
    for k, rows in kit.street(main, None, lambda x, z: shapely.contains_xy(MARKR, x, z), rng_for(A.seed, "covers"), offset_pt).items(): props[k] += rows
    log("props", {k: len(v) for k, v in props.items()}, "wires", len(wires))
    # ---- viaduct
    deck = shapely.union_all([q.buffer(2.6, cap_style="flat") for q in rails]).buffer(2).buffer(-2) if rails else Polygon(); DH = 5.9
    rail_h = lambda x, z: T.h(x, z) + DH
    if rails:  # smooth deck: long-wave terrain + clearance
        g = T.g.copy(); k = np.ones(9)/9
        for ax in (0, 1): g = np.apply_along_axis(lambda q: np.convolve(np.pad(q, 4, mode="edge"), k, "valid"), ax, g)
        TS = Terrain(T.x0, T.z0, np.maximum(g, T.g-.4)); rail_h = lambda x, z: TS.h(x, z) + DH
    under = shapely.union_all([ROADP.buffer(3.6), PARK.buffer(.5)])
    shapely.prepare(deck); 
    for k in list(props):
        if k in ("tree", "pole", "pole_lamp", "lamp"): props[k] = [p for p in props[k] if not deck.contains(Point(p[0], p[1]))]
    # ---- cells
    gx0, gz0 = math.floor(A.full[0]/cell), math.floor(A.full[1]/cell); gx1, gz1 = math.ceil(A.full[2]/cell), math.ceil(A.full[3]/cell)
    cells = [(cx, cz) for cz in range(gz0, gz1) for cx in range(gx0, gx1)]; bycell = defaultdict(list)
    for k, p in enumerate(bp): c = p.centroid; bycell[(math.floor(c.x/cell), math.floor(c.y/cell))].append(k)
    pcell = defaultdict(lambda: defaultdict(list))
    for kind, rows in props.items():
        for x, z, yaw, s, v, on in rows: pcell[(math.floor(x/cell), math.floor(z/cell))][kind].append((x, float(T.h(x, z)) + (KERB if on == "raise" else 0), z, yaw, s, v))
    wcell = defaultdict(list)
    for w_ in wires: wcell[(math.floor(w_[0]/cell), math.floor(w_[1]/cell))].append(w_)
    line_tree = STRtree([e["g"] for e in main]) if main else None; shapely.prepare(ASPH)
    def tenants(k):
        """Signs for a shop wall: each bay takes the nearest recorded business in the building, street-level trades first."""
        w = bl[k][1]["whole"]; mine = [j for j in ptree.query(w.buffer(4), predicate="intersects") if trade[j]] if ptree is not None else []; left = []
        for j in sorted(mine, key=lambda j: (-trade[j][1], prow[j]["id"])):
            if trade[j][0] not in [trade[o][0] for o in left]: left.append(j)
        def f(a, b, L, m):
            out = [None]*m; t = (np.asarray(a)-b)/L; here = sorted(left[:m], key=lambda j: float((np.array([places[j].x, places[j].y])-b)@t))
            for i, j in enumerate(here):
                out[int((i+.5)*m/len(here))] = trade[j][0]; left[:] = [o for o in left if trade[o][0] != trade[j][0]]   # several offices of one kind share one sign
            return out
        return f
    def wall_ctx(k):
        me = info[k]; p = bp[k]; front = main[me["edge"]] if main else None
        def f(a, b, n, L, style):
            m = (a+b)/2; probe = Point(m + n*1.3); near = [j for j in btree.query(probe) if j != k and bp[j].contains(probe)]
            if near or L < 1.2: return B.BLANK
            if style == B.GARAGE: 
                q = front["g"].interpolate(front["g"].project(probe)); v = np.array([q.x-m[0], q.y-m[1]]); v /= np.linalg.norm(v)+1e-9; return B.FRONT if v@n > .7 and me["lead"] else B.BLANK
            hit = line_tree.query(LineString([m+n*.5, m+n*30]), predicate="intersects"); 
            if len(hit) or shapely.contains_xy(PARK, *(m+n*4)):
                if style in (B.MIXED_BRICK, B.STRIP) and L > 3.2: return B.SHOP if len(hit) or shapely.contains_xy(PARK, *(m+n*8)) else B.WINDOWS
                if len(hit): return B.FRONT if me["lead"] else B.WINDOWS
            return B.WINDOWS
        return f
    kitblock = shapely.union_all([ASPH.buffer(.15), BU, WAT, R["drive"], R["walk"]]); shapely.prepare(kitblock)
    stats = {"tris": 0, "bytes": 0, "tris_max_cell": 0, "tris_far": 0}; man = {}
    def prism(q, x, y, z, r_, h):
        c = [(x-r_, z-r_), (x+r_, z-r_), (x+r_, z+r_), (x-r_, z+r_)]
        for a, b in zip(c, c[1:]+c[:1]): q.quad((b[0], y, b[1]), (b[0], y+h, b[1]), (a[0], y+h, a[1]), (a[0], y, a[1]), (0, 0, 0), [(0, 0)]*4)
    def one(cc):
        cx, cz = cc; ox, oz = cx*cell, cz*cell; bx = (ox, oz, ox+cell, oz+cell); o = np.array([ox, 0, oz]); W = CellWriter(cx, cz, cell); coll = defaultdict(list)
        for name in LAYERS:
            lift = {"road": 0, "park": 0, "white": .006, "yellow": .006}.get(name, KERB); p, i = surface(R[name], bx, T, lift)
            if not len(p): continue
            W.mesh("g_"+name, p-o, T.normal(p[:, 0], p[:, 2]), i, uv=p[:, [0, 2]])
            if name in ("white", "yellow"): continue
            coll[{"road": "asphalt", "park": "asphalt", "grass": "grass", "water": "grass"}.get(name, "concrete")].append((p-o)[i.ravel()])
        Q = Quads()
        for ring in lines(shapely.clip_by_rect(ASPH, *bx).boundary):
            c = np.asarray(ring.coords)
            for a, b in zip(c[:-1], c[1:]):
                if (abs(a[0]-b[0]) < 1e-6 and (abs(a[0]-bx[0]) < 1e-6 or abs(a[0]-bx[2]) < 1e-6)) or (abs(a[1]-b[1]) < 1e-6 and (abs(a[1]-bx[1]) < 1e-6 or abs(a[1]-bx[3]) < 1e-6)): continue
                d = b-a; L = np.hypot(*d)
                if L < .02: continue
                m = max(1, int(np.ceil(L/TILE))); n = np.array([-d[1], d[0]])/L
                if not shapely.contains_xy(ASPH, *((a+b)/2 + n*.04)): a, b = b, a; n = -n
                pts = [a+(b-a)*k/m for k in range(m+1)]
                for s, e in zip(pts[:-1], pts[1:]):
                    ys, ye = float(T.h(*s)), float(T.h(*e)); v = [(s[0], ys, s[1]), (s[0], ys+KERB, s[1]), (e[0], ye+KERB, e[1]), (e[0], ye, e[1])]
                    if np.dot(np.cross(np.subtract(v[1], v[0]), np.subtract(v[2], v[0])), (n[0], 0, n[1])) > 0: v = v[::-1]
                    Q.quad(*v, (n[0], 0, n[1]), [(s[0], s[1]), (s[0], s[1]), (e[0], e[1]), (e[0], e[1])])
        if Q.k: p, nr, i, uv, *_ = Q.arrays(); W.mesh("g_curbface", p-o, nr, i, uv=uv); coll["concrete"].append((p-o)[i.ravel()])
        kitrows = defaultdict(list); q, roof, sol = Quads(), Quads(), Quads(); fq, fr = Quads(), Quads()
        for k in bycell.get(cc, []):
            p = bp[k]; I = info[k]; c = p.centroid; ys = T.h(*np.asarray(p.exterior.coords).T); base = float(ys.min())+KERB
            wf = wall_ctx(k); geo = B.build(q, roof, sol, p, base, I["h"], I["style"], I["seed"], {"wall": wf, "roof": I["roof"], "tenants": tenants(k)}, fit=I["fit"])
            if geo:
                for kk, rows in kit.dress(p, I, base, wf, geo, lambda x, z, r_: not kitblock.intersects(Point(x, z).buffer(r_, 3)), rng_for(A.seed, "kit", round(c.x, 1), round(c.y, 1))).items(): kitrows[kk] += rows
            if p.area > 34: B.build(fq, fr, None, p, base, I["h"], I["style"], I["seed"], {"roof": I["roof"]}, far=True, fit=I["fit"])
        for nm, m in (("walls", q), ("roofs", roof)):
            if m.k: p, nr, i, uv, u2, c = m.arrays(); W.mesh(nm, p-o, nr, i, uv, u2, c)
        dk = shapely.clip_by_rect(deck, *bx) if rails else None
        if dk is not None and not dk.is_empty:
            D = Quads()
            for p in polys(dk):
                from .geom import triangulate
                tr = triangulate(p)
                if tr is None: continue
                v, t = tr; hh = rail_h(v[:, 0], v[:, 1]); k0 = D.k
                D.p += [(x, y, z) for (x, z), y in zip(v, hh)]; D.n += [(0, 1, 0)]*len(v); D.uv += [tuple(x) for x in v]; D.u2 += [(0, 0)]*len(v); D.c += [(1, 0, 0, 0)]*len(v); D.i += list((t+D.k).ravel()); D.k += len(v)
                D.p += [(x, y-1.3, z) for (x, z), y in zip(v, hh)]; D.n += [(0, -1, 0)]*len(v); D.uv += [tuple(x) for x in v]; D.u2 += [(0, 0)]*len(v); D.c += [(0, 0, 0, 0)]*len(v); D.i += list((t[:, ::-1]+D.k).ravel()); D.k += len(v)
                for ring in lines(p.boundary):
                    c = np.asarray(ring.segmentize(5).coords)
                    for a, b in zip(c[:-1], c[1:]):
                        m_ = (a+b)/2; edge = any(abs(a[s]-b[s]) < 1e-6 and abs(a[s]-bx[s+t]) < 1e-6 for s in (0, 1) for t in (0, 2)); d = b-a; L = np.hypot(*d)
                        if edge or L < .05: continue
                        n = np.array([d[1], -d[0]])/L
                        if shapely.contains_xy(deck, *(m_+n*.05)): n = -n
                        op = shapely.contains_xy(under, *m_); ya, yb = float(rail_h(*a)), float(rail_h(*b)); ba, bb_ = (ya-1.3, yb-1.3) if op else (float(T.h(*a))-.3, float(T.h(*b))-.3)
                        v = [(a[0], ba, a[1]), (a[0], ya+.9, a[1]), (b[0], yb+.9, b[1]), (b[0], bb_, b[1])]; nn = (n[0], 0, n[1])
                        if np.dot(np.cross(np.subtract(v[1], v[0]), np.subtract(v[2], v[0])), nn) > 0: v = v[::-1]
                        D.quad(*v, nn, [(0, w_[1]) for w_ in v], (0, 0), (0, 0, 0, 0)); v2 = v[::-1]; D.quad(*v2, (-nn[0], 0, -nn[2]), [(0, w_[1]) for w_ in v2])
            p, nr, i, uv, u2, c = D.arrays(); W.mesh("deck", p-o, nr, i, uv, u2, c); coll["solid"].append((p-o)[i.ravel()])
        pr_ = {**pcell.get(cc, {}), **kitrows}
        for kind, rows in sorted(pr_.items()):
            W.props(kind, [(x-ox, y, z-oz, a, s, v) for x, y, z, a, s, v in rows]); rad = {"tree": .2, "pole": .16, "pole_lamp": .16, "lamp": .12, "signal": .14, "hydrant": .16, "stop": .05, "mailbox": .28, "bin": .28, "cond": .38}.get(kind)
            for x, y, z, a, s, v in rows:
                if rad: prism(sol, x, y-.2, z, rad, 6 if kind != "hydrant" else 1.0)
                if kind == "fence":
                    ca, sa = math.cos(a), math.sin(a); s_, e_ = (x-ca, z+sa), (x+ca, z-sa)
                    for f_, t_ in ((s_, e_), (e_, s_)): sol.quad((f_[0], y, f_[1]), (f_[0], y+1.7, f_[1]), (t_[0], y+1.7, t_[1]), (t_[0], y, t_[1]), (0, 0, 0), [(0, 0)]*4)
                if kind == "car":
                    ca, sa = math.cos(a), math.sin(a); c = [(x+u*ca+w_*sa, z-u*sa+w_*ca) for u, w_ in ((-.88, -2.2), (.88, -2.2), (.88, 2.2), (-.88, 2.2))]
                    for s_, e_ in zip(c, c[1:]+c[:1]):
                        v = [(s_[0], y+.1, s_[1]), (s_[0], y+1.4, s_[1]), (e_[0], y+1.4, e_[1]), (e_[0], y+.1, e_[1])]; ce = np.subtract(v[0], (x, y, z)); n = np.cross(np.subtract(v[1], v[0]), np.subtract(v[2], v[0]))
                        if n[0]*ce[0]+n[2]*ce[2] > 0: v = v[::-1]
                        sol.quad(*v, (0, 0, 0), [(0, 0)]*4)
        if sol.k: coll["solid"].append(sol.soup()-o)
        wl = []
        for xa, za, xb, zb, yaw in wcell.get(cc, []):
            sx, sz = math.cos(yaw), -math.sin(yaw)
            for lat, hy in ((-.9, 9.3), (0, 9.5), (.9, 9.3), (.2, 7.0), (.2, 6.6)):
                P = [(xa+(xb-xa)*u+sx*lat, float(T.h(xa, za))*(1-u)+float(T.h(xb, zb))*u+hy-1.1*4*u*(1-u), za+(zb-za)*u+sz*lat) for u in np.linspace(0, 1, 7)]
                for a, b in zip(P[:-1], P[1:]): wl += [a, b]
        if wl: W.mesh("wires", np.array(wl)-o, None, np.arange(len(wl)), lines=True)
        for s, a in coll.items(): W.collision(s, np.concatenate(a))
        nb = W.save(out/f"c_{cx}_{cz}.cell"); F = CellWriter(cx, cz, cell)
        for nm, m in (("walls", fq), ("roofs", fr)):
            if m.k: p, nr, i, uv, u2, c = m.arrays(); F.mesh(nm, p-o, nr, i, uv, u2, c)
        fb = F.save(out/f"f_{cx}_{cz}.cell") if F.h["meshes"] else 0
        return cc, nb + fb, W.h["tris"], F.h["tris"]
    global _one; _one = one  # fork-inherited so the shared geometry is not pickled
    with multiprocessing.get_context("fork").Pool() as pool: done = pool.map(_call, cells, chunksize=4)
    for cc, nb, tr, ft in done:
        stats["bytes"] += nb; stats["tris"] += tr; stats["tris_max_cell"] = max(stats["tris_max_cell"], tr); stats["tris_far"] += ft; man[f"{cc[0]}_{cc[1]}"] = nb
    log("cells", len(cells), stats)
    # ---- fallback terrain + baked ground map
    from PIL import Image, ImageDraw
    PX = 1.0; w, h = int((T.g.shape[1]-1)*TILE*PX), int((T.g.shape[0]-1)*TILE*PX); im = Image.new("RGB", (w, h), (58, 70, 44)); dr = ImageDraw.Draw(im)
    for nm, colr in (("water", (30, 42, 50)), ("walk", (118, 116, 110)), ("drive", (92, 90, 86)), ("park", (52, 52, 53)), ("road", (44, 44, 46)), ("white", (170, 170, 165))):
        for p in polys(R[nm]):
            dr.polygon([((x-T.x0)*PX, (z-T.z0)*PX) for x, z in p.exterior.coords], fill=colr)
            for q in p.interiors: dr.polygon([((x-T.x0)*PX, (z-T.z0)*PX) for x, z in q.coords], fill=None if nm not in ("walk", "road", "park") else (58, 70, 44))
    for nm, colr in (("walk", (118, 116, 110)), ("park", (52, 52, 53)), ("road", (44, 44, 46))):  # second pass restores nested regions
        for p in polys(R[nm].buffer(0)):
            if not p.interiors: dr.polygon([((x-T.x0)*PX, (z-T.z0)*PX) for x, z in p.exterior.coords], fill=colr)
    im.save(out/"ground.png", optimize=True); (out/"terrain.bin").write_bytes(T.g.astype("<f4").tobytes())
    # ---- routing graph
    sub = defaultdict(list)
    G = {"nodes": [[x, z, round(float(T.h(x, z)), 2), int(i in junction), int(i in sig_nodes)] for i, (x, z) in enumerate(nodes)], "edges": []}
    for e in edges: G["edges"].append({"a": e["a"], "b": e["b"], "p": [round(float(v), 2) for xy in e["g"].simplify(.15).coords for v in xy[:2]], "w": e["w"], "n": e["lanes"], "o": int(e["oneway"]), "c": e["cls"], "s": e["name"], "v": e["mph"], "l": round(e["g"].length, 1), **({"k": e["ctl"]} if "ctl" in e else {})})  # k: control met at end a and end b, 1 stop sign, 2 signal
    (out/"graph.json").write_text(json.dumps(G, separators=(",", ":")))
    # ---- validation
    rep.update(cells=len(cells), nodes=len(nodes), edges=len(edges), junctions=len(junction), signal_junctions=len(sig_nodes), road_km=round(sum(e["g"].length for e in main)/1000, 2), playable_km2=round((A.bbox[2]-A.bbox[0])*(A.bbox[3]-A.bbox[1])/1e6, 3), props={k: len(v) for k, v in props.items()}, **stats)
    adj = defaultdict(set); [adj[e["a"]].add(e["b"]) or adj[e["b"]].add(e["a"]) for e in main]; seen, comp = set(), []
    for n in adj:
        if n in seen: continue
        st, c = [n], 0; seen.add(n)
        while st:
            u = st.pop(); c += 1
            for v in adj[u]-seen: seen.add(v); st.append(v)
        comp.append(c)
    gr = []
    for e in main:
        d = np.arange(0, e["g"].length, 8.0)
        if len(d) > 1: P = np.array([e["g"].interpolate(x).coords[0] for x in d]); gr.append(np.abs(np.diff(T.h(P[:, 0], P[:, 1])))/8)
    rep["checks"] = {"graph_components_main": sorted(comp, reverse=True)[:6], "max_road_grade_pct": round(float(max(g_.max() for g_ in gr))*100, 2) if gr else 0, "ground_area_gap_m2": round(fullbox.area - shapely.union_all([R[k].intersection(fullbox) for k in ("road", "park", "curb", "walk", "drive", "grass", "water")]+[BU.intersection(fullbox)]).area, 2)}
    (out/"manifest.json").write_text(json.dumps({"id": A.cfg["id"], "name": A.cfg["name"], "cell": cell, "bounds": [round(v, 2) for v in A.bbox], "full": [round(v, 2) for v in A.full], "terrain": {"x0": T.x0, "z0": T.z0, "step": TILE, "nx": T.g.shape[1], "nz": T.g.shape[0]}, "spawns": A.cfg.get("spawns", {}), "cells": man, "attribution": A.cfg.get("attribution", "")}, separators=(",", ":")))
    ck = rep["checks"]; bad = [m for ok, m in ((len(ck["graph_components_main"]) == 1, "road network is split"), (ck["max_road_grade_pct"] <= 12, "road steeper than 12 %"), (ck["ground_area_gap_m2"] <= 25, "gaps in the ground")) if not ok]
    if bad: raise SystemExit("world build rejected: "+"; ".join(bad)+" "+json.dumps(ck))
    ((Path(out) if out else A.dir)/"report.json").write_text(json.dumps(rep, indent=1, sort_keys=True)+"\n"); log("done", json.dumps(rep["checks"])); return rep

if __name__ == "__main__":
    ap = argparse.ArgumentParser(); ap.add_argument("area", type=Path); ap.add_argument("--cell", type=int); ap.add_argument("--out", type=Path); a = ap.parse_args(); build(a.area, a.cell, a.out)
