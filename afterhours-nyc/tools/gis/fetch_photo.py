"""Mosaic the public-domain NOAA aerial photos over an area into the local frame.

  python tools/gis/fetch_photo.py data/geo/valley_stream/area.json OUT.npz

Source: NOAA National Geodetic Survey, Hurricane Sandy emergency response imagery, flown 4 November 2012, 0.35 m
pixels, from the `noaa-eri-pds` bucket. It covers the southern third of the Valley Stream slice. The photo itself stays outside
Git and is never drawn in the game: measure_buildings.py takes one average roof colour per building from it.
"""
import argparse, json, tempfile, urllib.request
from pathlib import Path
import numpy as np, rasterio
from rasterio.transform import from_origin
from rasterio.warp import Resampling, reproject

URL = "https://noaa-eri-pds.s3.amazonaws.com/2012_Hurricane_Sandy/nov04aJpegTiles_GCS_NAD83/nov04aC{}n.tif"; STEP, TILE = .35, 1.5/60

def dms(v): s = round(v*3600); return s//3600, s % 3600//60, s % 60

def main():
    ap = argparse.ArgumentParser(); ap.add_argument("area", type=Path); ap.add_argument("out"); a = ap.parse_args(); cfg = json.loads(a.area.read_text()); w, s, e, n = cfg["bbox_wgs84"]; m = cfg["fetch_margin_deg"]
    crs = f"+proj=tmerc +lat_0={(s+n)/2} +lon_0={(w+e)/2} +k=1 +x_0=0 +y_0=0 +ellps=GRS80 +units=m"; X = (e-w)/2+m; Z = (n-s)/2+m; hx, hz = np.ceil(X*84500), np.ceil(Z*111100); T = from_origin(-hx, hz, STEP, STEP); W, H = int(2*hx/STEP), int(2*hz/STEP); out = np.zeros((3, H, W), "u1")
    tiles = [(i*TILE, j*TILE) for i in range(int(-(e+m)/TILE), int(-(w-m)/TILE)+2) for j in range(int((s-m)/TILE), int((n+m)/TILE)+2)]; used = 0   # named by the west edge and the south edge
    with tempfile.TemporaryDirectory() as d:
        for lon, lat in tiles:
            f = Path(d)/"t.tif"
            try: urllib.request.urlretrieve(URL.format("%03d%02d%02dw%02d%02d%02d" % (*dms(lon), *dms(lat))), f)
            except urllib.error.HTTPError: continue
            with rasterio.open(f) as r:
                t = np.zeros_like(out)
                for b in range(3): reproject(rasterio.band(r, b+1), t[b], dst_transform=T, dst_crs=crs, resampling=Resampling.bilinear)
            k = out.sum(0) == 0; out[:, k] = t[:, k]; used += t.any()
    np.savez(a.out, rgb=out.transpose(1, 2, 0), at=np.array([-hx, -hz, STEP])); print(used, "tiles, covering %.0f%% of the area" % (100*(out.sum(0) > 0).mean()))

if __name__ == "__main__": main()
