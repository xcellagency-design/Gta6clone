"""Download a public-domain USDA aerial photo (NAIP) over an area into the local frame.

  python tools/gis/fetch_naip.py data/geo/valley_stream/area.json OUT.npz [--item ID]

Four bands (red, green, blue, near infrared), 0.6 m source pixels, whole area. Read through Microsoft Planetary
Computer, which hosts the USDA files. The photo stays outside Git and is never drawn in the game:
measure_buildings.py takes one average colour per roof from it.
"""
import argparse, io, json, urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import numpy as np, rasterio
from rasterio.transform import from_origin
from rasterio.warp import Resampling, reproject

API = "https://planetarycomputer.microsoft.com/api/data/v1/item/bbox/{:.6f},{:.6f},{:.6f},{:.6f}/{}x{}.tif?"; STEP, N = .5, 4
SUN = (170, 68)  # azimuth and height in degrees on the 2024 flight; estimated from its short shadows, no flight time is published

def main():
    ap = argparse.ArgumentParser(); ap.add_argument("area", type=Path); ap.add_argument("out"); ap.add_argument("--item", default="ny_m_4007319_sw_18_060_20240702"); a = ap.parse_args()
    cfg = json.loads(a.area.read_text()); w, s, e, n = cfg["bbox_wgs84"]; m = cfg["fetch_margin_deg"]; mx = np.cos(np.radians((s+n)/2))*111320
    crs = f"+proj=tmerc +lat_0={(s+n)/2} +lon_0={(w+e)/2} +k=1 +x_0=0 +y_0=0 +ellps=GRS80 +units=m"; hx, hz = np.ceil(((e-w)/2+m)*mx), np.ceil(((n-s)/2+m)*111100); T = from_origin(-hx, hz, STEP, STEP); shape = (int(2*hz/STEP), int(2*hx/STEP))
    q = urllib.parse.urlencode({"collection": "naip", "item": a.item, "assets": "image", "asset_bidx": "image|1,2,3,4", "resampling": "bilinear"}); X, Y = np.linspace(w-m-2e-4, e+m+2e-4, N+1), np.linspace(s-m-2e-4, n+m+2e-4, N+1); o = 3e-5
    def tile(k):
        b = (X[k % N]-o, Y[k//N]-o, X[k % N+1]+o, Y[k//N+1]+o); url = API.format(*b, int((b[2]-b[0])*mx/STEP), int((b[3]-b[1])*111100/STEP))+q
        with urllib.request.urlopen(url, timeout=60) as r: return r.read()
    with ThreadPoolExecutor(4) as p: data = list(p.map(tile, range(N*N)))
    out = np.zeros((4, *shape), "u1")
    for d in data:
        with rasterio.open(io.BytesIO(d)) as r:
            t = np.zeros_like(out)
            for b in range(4): reproject(rasterio.band(r, b+1), t[b], dst_transform=T, dst_crs=crs, resampling=Resampling.bilinear)
        k = out.sum(0) == 0; out[:, k] = t[:, k]
    np.savez(a.out, rgb=out.transpose(1, 2, 0), at=np.array([-hx, -hz, STEP]), sun=np.array(SUN)); print(a.item, out.shape, "covering %.0f%% of the area" % (100*(out.sum(0) > 0).mean()))

if __name__ == "__main__": main()
