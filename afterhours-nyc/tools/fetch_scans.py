#!/usr/bin/env python3
"""Download the photo-scanned source maps for make_pbr.py from Poly Haven (CC0, no account).

  python tools/fetch_scans.py [DIR]        fetch what tools/scans.json pins and check every MD5
  python tools/fetch_scans.py --pin        rewrite the pins from the service (after changing PICKS)

DIR defaults to .cache/scans, which is not committed: the built texture arrays are."""
import hashlib, json, sys, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
PICKS = {"asphalt": "tarred_gravel", "concrete": "gravel_concrete", "grass": "leafy_grass", "brick": "red_brick",
         "metal": "corrugated_iron_02", "bark": "bark_willow_02", "wood": "old_planks_02", "litter": "leaves_forest_ground"}
MAPS = {"albedo": "Diffuse", "normal": "nor_gl", "rough": "Rough", "ao": "AO", "height": "Displacement"}
PINS = Path(__file__).with_name("scans.json"); HOSTS = ("https://api.polyhaven.com/", "https://dl.polyhaven.org/")

def get(url):
    assert url.startswith(HOSTS), url
    return urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "texture-fetch/1.0"}), timeout=60).read()

def pin():
    out = {}
    for layer, i in PICKS.items():
        info = json.loads(get(HOSTS[0]+"info/"+i)); files = json.loads(get(HOSTS[0]+"files/"+i))
        out[layer] = {"id": i, "name": info["name"], "authors": sorted(info["authors"]), "licence": "CC0 1.0", "page": "https://polyhaven.com/a/"+i, "metres": [round(v/1000, 3) for v in info["dimensions"][:2]],
                      "files": {k: {q: files[m]["1k"]["jpg"][q] for q in ("url", "md5")} for k, m in MAPS.items()}}
    PINS.write_text(json.dumps(out, indent=1)+"\n")

def fetch(root):
    def one(job):
        path, f = job
        if not path.exists() or hashlib.md5(path.read_bytes()).hexdigest() != f["md5"]:
            data = get(f["url"]); assert hashlib.md5(data).hexdigest() == f["md5"], f"checksum mismatch: {f['url']}"
            path.parent.mkdir(parents=True, exist_ok=True); path.write_bytes(data)
        return path
    jobs = [(root/layer/f"{k}.jpg", f) for layer, s in json.loads(PINS.read_text()).items() for k, f in s["files"].items()]
    print(len(list(ThreadPoolExecutor(6).map(one, jobs))), "maps in", root)

if __name__ == "__main__":
    if "--pin" in sys.argv: pin()
    fetch(Path(next((a for a in sys.argv[1:] if not a.startswith("-")), ".cache/scans")))
