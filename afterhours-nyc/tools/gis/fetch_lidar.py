"""Download the open USGS lidar points over an area and keep them as one compact file.

  python tools/gis/fetch_lidar.py data/geo/valley_stream/area.json OUT.npz [--depth N]

Source: USGS 3D Elevation Program, "NY LongIsland Z18 2014", public domain, read from the
`usgs-lidar-public` bucket (Entwine Point Tiles, web-mercator). Points are written in the area's local
frame: x east, z south, y metres NAVD88. The file is large, so it stays outside Git; measure_buildings.py
turns it into the small table the world builder reads.
"""
import argparse, concurrent.futures as cf, io, json, urllib.request
from pathlib import Path
import laspy, numpy as np
from pyproj import Transformer

SET = "USGS_LPC_NY_LongIsland_Z18_2014_LAS_2015"
URL = f"https://s3-us-west-2.amazonaws.com/usgs-lidar-public/{SET}"

def get(path):
    for k in range(4):
        try:
            with urllib.request.urlopen(f"{URL}/{path}", timeout=60) as r: return r.read()
        except Exception:
            if k == 3: raise

def main():
    ap = argparse.ArgumentParser(); ap.add_argument("area"); ap.add_argument("out"); ap.add_argument("--depth", type=int, default=30); a = ap.parse_args()
    cfg = json.loads(Path(a.area).read_text()); w, s, e, n = cfg["bbox_wgs84"]; m = cfg["fetch_margin_deg"]
    to3857 = Transformer.from_crs(4326, 3857, always_xy=True); X0, Y0 = to3857.transform(w-m, s-m); X1, Y1 = to3857.transform(e+m, n+m)
    ept = json.loads(get("ept.json")); B = ept["bounds"]; size = B[3]-B[0]
    def hits(k):
        d, x, y, _ = k; c = size / 2**d; return B[0]+x*c < X1 and B[0]+(x+1)*c > X0 and B[1]+y*c < Y1 and B[1]+(y+1)*c > Y0
    keys, todo = [], ["0-0-0-0"]
    while todo:
        with cf.ThreadPoolExecutor(16) as ex: pages = list(ex.map(lambda r: json.loads(get(f"ept-hierarchy/{r}.json")), todo))
        nxt = []
        for page in pages:
            for key, cnt in page.items():
                k = tuple(map(int, key.split("-")))
                if k[0] > a.depth or not hits(k): continue
                if cnt == -1: nxt.append(key)
                elif cnt > 0: keys.append(key)
        todo = nxt
    keys = sorted(set(keys)); print(len(keys), "tiles")
    local = Transformer.from_crs(3857, f"+proj=tmerc +lat_0={(s+n)/2} +lon_0={(w+e)/2} +k=1 +x_0=0 +y_0=0 +ellps=GRS80 +units=m", always_xy=True)
    def load(key):
        p = laspy.read(io.BytesIO(get(f"ept-data/{key}.laz"))); x, y, z = np.asarray(p.x), np.asarray(p.y), np.asarray(p.z)
        k = (x > X0) & (x < X1) & (y > Y0) & (y < Y1); lx, ly = local.transform(x[k], y[k])
        return np.column_stack([lx, -ly, z[k]]).astype("<f4"), np.asarray(p.classification)[k].astype("u1"), np.asarray(p.return_number)[k].astype("u1"), np.asarray(p.number_of_returns)[k].astype("u1"), np.asarray(p.intensity)[k].astype("<u2")
    with cf.ThreadPoolExecutor(12) as ex: parts = list(ex.map(load, keys))
    P, c, r, nr, i = (np.concatenate(v) for v in zip(*parts)); np.savez(a.out, p=P, cls=c, ret=r, nret=nr, inten=i)
    print(len(P), "points", "classes", dict(zip(*[v.tolist() for v in np.unique(c, return_counts=True)])))

if __name__ == "__main__": main()
