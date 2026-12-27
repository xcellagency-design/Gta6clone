#!/usr/bin/env python3
"""Step 1 of the world pipeline: acquire permitted geographic data.

Pulls only the bytes needed for one bounding box from the public Overture Maps
release on AWS Open Data (GeoParquet, ranged reads) and the USGS 3DEP 1/3
arc-second DEM. Writes a small, committed source extract:

  data/geo/<area>/source/{buildings,segments,places,land_use,water}.json.gz
  data/geo/<area>/source/dem.npz
  data/geo/<area>/source/provenance.json

Usage: fetch_overture.py data/geo/valley_stream/area.json
"""
import concurrent.futures as cf, datetime, gzip, io, json, os, re, sys, threading, time
from pathlib import Path
import numpy as np, pyarrow.parquet as pq, requests, shapely
from shapely.geometry import box, mapping

RELEASE = "2026-12-16.0"
BUCKET = "https://overturemaps-us-west-2.s3.amazonaws.com"
DEM = "https://prd-tnm.s3.amazonaws.com/StagedProducts/Elevation/13/TIFF/current/{t}/USGS_13_{t}.tif"
LAYERS = {
    "buildings": ("buildings", "building"),
    "segments": ("transportation", "segment"),
    "places": ("places", "place"),
    "land_use": ("base", "land_use"),
    "water": ("base", "water"),
    "infrastructure": ("base", "infrastructure"),
}
_tls = threading.local()

def session():
    if not hasattr(_tls, "s"):
        _tls.s = requests.Session()
        _tls.s.headers["User-Agent"] = "geodata-pipeline/1.0"
    return _tls.s

def get_range(url, a, b):
    for i in range(5):
        try:
            r = session().get(url, headers={"Range": f"bytes={a}-{b-1}"}, timeout=60)
            r.raise_for_status()
            return r.content
        except requests.RequestException:
            if i == 4: raise
            time.sleep(1.5 * (i + 1))

class RangeFile(io.RawIOBase):
    """Seekable read-only HTTP file with a pre-read tail (the parquet footer)."""
    def __init__(self, url, size, tail=1 << 19):
        self.url, self.size, self.pos = url, size, 0
        self.t0 = max(0, size - tail); self.tail = get_range(url, self.t0, size)
    def readable(self): return True
    def seekable(self): return True
    def tell(self): return self.pos
    def seek(self, o, w=0):
        self.pos = o if w == 0 else (self.pos + o if w == 1 else self.size + o); return self.pos
    def read(self, n=-1):
        if n < 0: n = self.size - self.pos
        a, b = self.pos, min(self.size, self.pos + n)
        if a >= b: return b""
        d = self.tail[a - self.t0:b - self.t0] if a >= self.t0 else get_range(self.url, a, b)
        self.pos = b; return d

def list_files(theme, typ):
    out, tok = [], None
    while True:
        p = {"list-type": "2", "prefix": f"release/{RELEASE}/theme={theme}/type={typ}/"}
        if tok: p["continuation-token"] = tok
        x = session().get(BUCKET + "/", params=p, timeout=60).text
        out += [(k, int(s)) for k, s in re.findall(r"<Key>([^<]+\.parquet)</Key>.*?<Size>(\d+)</Size>", x, re.S)]
        m = re.search(r"<NextContinuationToken>([^<]+)", x)
        if not m: return out
        tok = m.group(1)

def scan(args):
    key, size, bb = args
    f = RangeFile(f"{BUCKET}/{key}", size); pf = pq.ParquetFile(f); md = pf.metadata
    idx = {md.schema.column(i).path: i for i in range(md.num_columns)}
    hits = []
    for g in range(md.num_row_groups):
        rg = md.row_group(g); s = lambda n: rg.column(idx["bbox." + n]).statistics
        if s("xmin").min <= bb[2] and s("xmax").max >= bb[0] and s("ymin").min <= bb[3] and s("ymax").max >= bb[1]:
            hits.append(g)
    rows = []
    for g in hits:
        t = pf.read_row_group(g); b = t.column("bbox").combine_chunks()
        fl = {n: np.asarray(b.field(n)) for n in ("xmin", "xmax", "ymin", "ymax")}
        m = (fl["xmin"] <= bb[2]) & (fl["xmax"] >= bb[0]) & (fl["ymin"] <= bb[3]) & (fl["ymax"] >= bb[1])
        rows += t.filter(m).to_pylist()
    return rows

def clean(v):
    if isinstance(v, dict): return {k: clean(x) for k, x in v.items() if x is not None}
    if isinstance(v, (list, tuple)): return [clean(x) for x in v]
    if isinstance(v, (datetime.date, datetime.datetime)): return v.isoformat()
    if isinstance(v, bytes): return None
    return v

def main():
    area_file = Path(sys.argv[1]); area = json.loads(area_file.read_text())
    only = set(sys.argv[2:]) or set(LAYERS) | {"dem"}
    out = area_file.parent / "source"; out.mkdir(exist_ok=True)
    m = area["fetch_margin_deg"]; w, s, e, n = area["bbox_wgs84"]; bb = (w - m, s - m, e + m, n + m)
    pfile = out / "provenance.json"
    prov = json.loads(pfile.read_text()) if pfile.exists() else {"layers": {}}
    prov.update(area=area["id"], fetched_bbox=bb)
    today = datetime.date.today().isoformat()
    for name, (theme, typ) in LAYERS.items():
        if name not in only: continue
        t0 = time.time(); files = list_files(theme, typ); feats = []
        with cf.ThreadPoolExecutor(24) as ex:
            for rows in ex.map(scan, [(k, z, bb) for k, z in files]):
                for r in rows:
                    g = shapely.from_wkb(r.pop("geometry"))
                    if not g.intersects(box(*bb)): continue
                    r.pop("bbox", None); r = clean(r)
                    if name == "places":  # keep only what the game needs: no business names, contacts or addresses
                        r = {"id": r["id"], "categories": r.get("categories") or r.get("taxonomy") or r.get("basic_category"), "sources": [{"dataset": q.get("dataset")} for q in r.get("sources", [])]}
                    r["geometry"] = mapping(shapely.set_precision(g, 1e-7)); feats.append(r)
        feats.sort(key=lambda r: r["id"])
        with gzip.GzipFile(out / f"{name}.json.gz", "wb", mtime=0) as f:
            f.write(json.dumps(feats, separators=(",", ":")).encode())
        srcs = {}
        for r in feats:
            for q in r.get("sources", []): srcs[q.get("dataset", "?")] = srcs.get(q.get("dataset", "?"), 0) + 1
        prov["layers"][name] = {"provider": "Overture Maps Foundation", "release": RELEASE, "theme": theme, "type": typ,
                                "features": len(feats), "upstream_datasets": srcs, "accessed": today}
        print(f"{name}: {len(feats)} features from {len(files)} files in {time.time()-t0:.0f}s {srcs}", flush=True)
    if "dem" in only:
        import rasterio
        from rasterio.windows import from_bounds
        tile = "n%02dw%03d" % (int(np.ceil(bb[3])), int(np.ceil(-bb[0]))); url = DEM.format(t=tile)
        with rasterio.open("/vsicurl/" + url) as d:
            win = from_bounds(*bb, d.transform).round_offsets().round_lengths(); a = d.read(1, window=win); tr = d.window_transform(win)
            np.savez_compressed(out / "dem.npz", z=a.astype(np.float32), transform=np.array(tr[:6]), crs=str(d.crs))
        prov["layers"]["dem"] = {"provider": "USGS 3D Elevation Program", "url": url, "resolution": "1/3 arc-second (~10 m)",
            "vertical_datum": "NAVD88 metres", "shape": list(a.shape), "min_m": float(a.min()), "max_m": float(a.max()), "accessed": today}
        print("dem", a.shape, a.min(), a.max())
    pfile.write_text(json.dumps(prov, indent=1, sort_keys=True) + "\n")

if __name__ == "__main__": main()
