"""Find paved yards, car parks and forecourts in the aerial photos.

  python -m tools.gis.measure_ground data/geo/valley_stream/area.json NEW.npz OLD.npz

Living plants are bright in near infrared, pavement is not. The threshold comes from the photo's own roads and from
mapped lawns. A spot counts as paved only if both photos (two different years) agree. Writes `source/ground.json.gz`:
[kind, ring, holes...] with kind "asphalt" (dark), "paved" (light). Prints how often mapped car parks,
which play no part in the threshold, come out paved.
"""
import argparse, gzip, json, sys
from pathlib import Path
import numpy as np, rasterio.features, shapely
from affine import Affine
from scipy import ndimage as nd
from shapely.geometry import shape
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.world_builder.build_area import Area
from tools.world_builder.geom import polys

DRIVEN = ("residential", "secondary", "tertiary", "primary", "trunk"); LAWN = ("pitch", "park", "recreation_ground", "grass", "golf_course", "cemetery", "track")

def disk(r): y, x = np.mgrid[-r:r+1, -r:r+1]; return x*x+y*y <= r*r+.5

def main():
    ap = argparse.ArgumentParser(); ap.add_argument("area", type=Path); ap.add_argument("photos", nargs="+"); a = ap.parse_args(); A = Area(a.area); build = [q for b in A.load("buildings") for q in polys(b["g"])]; land, infra = A.load("land_use"), A.load("infrastructure"); seg = A.load("segments"); water = [w["g"] for w in A.load("water")]
    votes = []; first = None
    for path in a.photos:
        d = np.load(path); I = d["rgb"].astype(float); x0, z0, st = d["at"]; T = Affine(st, 0, x0, 0, st, z0); H, W = I.shape[:2]; mask = lambda gs: rasterio.features.rasterize([g for g in gs if not g.is_empty], (H, W), transform=T, fill=0, default_value=1).astype(bool) if gs else np.zeros((H, W), bool)
        dx, dz = align(I, x0, z0, st, build); I = nd.shift(I, (-dz/st, -dx/st, 0), order=1, mode="nearest"); nd_ = nd.uniform_filter((I[..., 3]-I[..., 0])/(I[..., 3]+I[..., 0]+1), 3); lum = I[..., :3].mean(2)
        roof = mask([q.buffer(1.) for q in build]); road = mask([s["g"].buffer(2.5) for s in seg if s.get("class") in DRIVEN]) & ~roof; lawn = mask([l["g"].buffer(-4) for l in land if l.get("class") in LAWN]) & ~roof & ~road
        best = max(np.linspace(-.3, .5, 81), key=lambda t: (nd_[road] < t).mean()+(nd_[lawn] >= t).mean()); print(Path(path).name, "shift", (dx, dz), "threshold %.2f; roads paved %.0f%%, mapped lawns green %.0f%%" % (best, 100*(nd_[road] < best).mean(), 100*(nd_[lawn] >= best).mean()))
        votes.append(nd_ < best)
        if first is None: first = I, lum, np.median(lum[road])
    I, lum, ref = first; paved = np.logical_and.reduce(votes); carp = mask([i["g"].buffer(-2) for i in infra if i.get("class") == "parking" and i["g"].area > 60]) & ~roof; print("mapped car parks found paved: %.0f%% of %d m2" % (100*paved[carp].mean(), carp.sum()*st*st))
    wet = mask([w.buffer(3) for w in water if w.area > 0]) | (I[..., 2] > I[..., 0]*1.28) & (I[..., 1] > I[..., 0]*1.12)   # rivers, and swimming pools by their colour
    keep = nd.binary_opening(nd.binary_closing(paved & ~roof, disk(2)), disk(2)) & ~wet; dark = nd.median_filter(lum, 9) < ref*1.18
    out = []; rep = {}
    for kind, m, least in (("asphalt", keep & nd.binary_opening(nd.binary_closing(dark, disk(3)), disk(3)), 60), ("paved", None, 30)):
        if m is None: m = keep & ~asphalt
        if kind == "asphalt": m = rasterio.features.sieve(m.astype("u1"), int(least/st/st)).astype(bool) & keep; asphalt = m
        m = rasterio.features.sieve(m.astype("u1"), int(least/st/st), connectivity=4).astype(bool); tot = 0
        for g, v in rasterio.features.shapes(m.astype("u1"), m, connectivity=4, transform=T):
            for q in polys(shape(g).simplify(1.1).buffer(0)):
                if q.area < least or abs(q.centroid.x) > -x0 or abs(q.centroid.y) > -z0: continue
                tot += q.area; out.append([kind]+[[[round(x, 1), round(y, 1)] for x, y in r.coords[:-1]] for r in (q.exterior, *(h for h in q.interiors if shapely.Polygon(h).area > 12))])
        rep[kind] = (sum(o[0] == kind for o in out), int(tot))
    print("shapes and m2", rep, "vertices", sum(len(r) for o in out for r in o[1:]))
    with gzip.GzipFile(A.dir/"source"/"ground.json.gz", "wb", mtime=0) as f: f.write(json.dumps(out, separators=(",", ":")).encode())

def align(I, x0, z0, st, build):
    """The shift at which building outlines sit on the strongest edges of the photo."""
    H, W = I.shape[:2]; L = I[..., :3].sum(2); g = np.hypot(nd.sobel(L, 0), nd.sobel(L, 1)); g = np.minimum(g, np.percentile(g, 97)); P = np.vstack([shapely.get_coordinates(shapely.line_interpolate_point(q.exterior, np.arange(0, q.length, 1.))) for q in build if q.area > 40]); at = lambda dx, dz: g[((P[:, 1]+dz-z0)/st).astype(int).clip(0, H-1), ((P[:, 0]+dx-x0)/st).astype(int).clip(0, W-1)].mean()
    return max(((x, z) for x in np.arange(-3, 3.1, .5) for z in np.arange(-3, 3.1, .5)), key=lambda s: at(*s))

if __name__ == "__main__": main()
