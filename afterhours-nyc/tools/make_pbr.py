#!/usr/bin/env python3
"""PBR surface library -> assets/textures/pbr. Every surface has matching albedo, normal and
ORH (occlusion, roughness, height) maps, stacked as layers of one texture array per map type.

  python tools/make_pbr.py [--scans DIR]

Without --scans every layer is synthesised here. With it (python tools/fetch_scans.py, then
--scans .cache/scans; this is how the committed arrays are made), the eight layers pinned in
tools/scans.json come from CC0 photo scans. Siding, stucco, shingle and membrane stay synthesised.
Layer order is shared with game/shaders/pbr.gdshaderinc: change both together."""
import argparse, json
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter
O = Path("assets/textures/pbr"); O.mkdir(parents=True, exist_ok=True); N = 1024
LAYERS = ["asphalt", "concrete", "grass", "brick", "siding", "stucco", "shingle", "metal", "bark", "wood", "litter", "membrane"]
Y, X = np.mgrid[0:N, 0:N]; f_ = np.fft.fftfreq(N)*N; K = np.hypot(*np.meshgrid(f_, f_))
def band(lo, hi, seed, slope=0.0, ax=1.0, ay=1.0):
    k = K if ax == ay == 1 else np.hypot(*np.meshgrid(f_*ax, f_*ay)); a = np.where((k >= lo) & (k <= hi), np.maximum(k, 1)**slope, 0); r = np.random.default_rng(seed)
    x = np.fft.ifft2(a*np.exp(2j*np.pi*r.random((N, N)))).real; return (x-x.mean())/x.std()
def ss(a, b, x): t = np.clip((x-a)/(b-a), 0, 1); return t*t*(3-2*t)
def vor(n, seed, k=2):
    p = np.random.default_rng(seed).random((n, 2)); d, i = cKDTree(p, boxsize=1).query(np.stack([(X+.5)/N, (Y+.5)/N], -1).reshape(-1, 2) % 1, k=k); return (d*np.sqrt(n)).reshape(N, N, k), i[:, 0].reshape(N, N)
wrapb = lambda h, s: gaussian_filter(h, s, mode="wrap")
def normal(h, s):  # h in texels of height; OpenGL convention (y up)
    dx = (np.roll(h, -1, 1)-np.roll(h, 1, 1))*.5*s; dy = (np.roll(h, -1, 0)-np.roll(h, 1, 0))*.5*s; n = np.stack([-dx, dy, np.ones_like(h)], -1); return n/np.linalg.norm(n, axis=-1, keepdims=True)
def ao(h, s=1.0): return np.clip(1-s*sum(np.maximum(wrapb(h, r)-h, 0)/r for r in (2, 5, 12)), 0, 1)
mix = lambda a, b, t: np.asarray(a)*(1-t[..., None]) + np.asarray(b)*t[..., None]
def rnd(i, seed, lo=0, hi=1): return lo+(hi-lo)*np.random.default_rng(seed).random(i.max()+1)[i]

def asphalt():  # 2 m tile
    h = band(40, 500, 1, -.6)*.35; c = np.ones((N, N, 3))*[.050, .050, .052]*(1+.12*band(3, 60, 2, -1)[..., None])
    for n, s, rise in ((14000, 3, 1.5), (5200, 4, 2.6), (1700, 5, 3.6)):
        d, i = vor(n, s); keep = rnd(i, s+50) < (.75 if n > 9000 else .55); m = ss(.50, .30, d[..., 0]+.07*band(60, 300, s+9)*.5)*keep; top = rnd(i, s+20, .35, 1); h = np.maximum(h, m*rise*top)
        tone = rnd(i, s+30, .055, .21)**1.0; hue = rnd(i, s+40, -1, 1)[..., None]*[.09, .0, -.10]; st = tone[..., None]*(1+hue); c = c*(1-m[..., None]*.85)+st*m[..., None]*.85
    return c, h, .93-.16*ss(.8, 3, h), 1.0, 2.0
def concrete():  # 1.5 m
    b = band(2, 40, 11, -1.3); g = band(90, 500, 12, -.2); d, i = vor(1500, 13); pit = ss(.16, .05, d[..., 0])*(rnd(i, 14) < .35); h = g*.35+b*.5-pit*3+band(60, 260, 15, 0, 1, 9)*.35
    c = np.ones((N, N, 3))*[.33, .318, .295]*(1+.09*b+.055*g)[..., None]; return c*(1-.5*pit)[..., None], h, .86+.05*g*.5-.05*b*.5, .9, 1.5
def strokes(n, seed, L, w, cols, bg, spread=np.pi, base=0):
    s = 2; im = Image.new("RGB", (N*s, N*s), bg); hm = Image.new("L", (N*s, N*s), 0); a, b = ImageDraw.Draw(im), ImageDraw.Draw(hm); r = np.random.default_rng(seed)
    for k in range(n):
        x, y = r.random(2)*N*s; t = base+r.uniform(-spread, spread); l = r.uniform(*L)*s; q = k/n; cc = cols[r.integers(len(cols))]; sh = (.35+.65*q)*r.uniform(.8, 1.15); bend = r.uniform(-.5, .5)
        for ox in (0, -N*s if x > N*s-l else 0, N*s if x < l else 0):
            for oy in (0, -N*s if y > N*s-l else 0, N*s if y < l else 0):
                if (ox and oy) or (ox == 0 and oy == 0) or ox or oy:
                    p = [(x+ox, y+oy), (x+ox+np.cos(t)*l*.5, y+oy+np.sin(t)*l*.5), (x+ox+np.cos(t+bend)*l, y+oy+np.sin(t+bend)*l)]; a.line(p, tuple(int(min(255, v*sh)) for v in cc), int(w*s)); b.line(p, int(40+215*q), int(w*s))
    lin = lambda i: (np.asarray(i.resize((N, N), Image.LANCZOS), float)/255); return lin(im)**2.2, lin(hm)
def grass():  # 1.6 m; seen between and below the instanced blades
    c, h = strokes(26000, 21, (18, 46), 2.2, [(92, 112, 48), (78, 100, 40), (112, 122, 60), (128, 122, 74), (64, 88, 34)], (38, 40, 22)); return c*(1+.10*band(2, 14, 22, -1))[..., None], h*7, .93-.1*h, .8, 1.2
def brick():  # 0.96 x 0.64 m, 4 bricks x 8 courses
    ch, bw = N/8, N/4; wob = band(3, 14, 31, -.8)*1.6; yy = (Y+wob) % N; row = (yy//ch).astype(int) % 8; xs = (X+(row % 2)*bw/2+wob) % N; col = (xs//bw).astype(int) % 4; fx = np.minimum(xs % bw, bw-xs % bw); fy = np.minimum(yy % ch, ch-yy % ch)
    e = np.minimum(fx, fy*1.05); rough = band(12, 90, 32, -.6); m = ss(5, 11, e+rough*1.6); idx = row*4+col; g = band(60, 480, 33, -.3); chip = ss(1.5, 2.3, band(16, 70, 34, -.4))*ss(26, 8, e)
    h = m*(7-3.5*chip+rnd(idx, 35, -1, 1)*.9)+g*.45*m+(1-m)*(band(80, 500, 36)*.4+.6); t = rnd(idx, 37, .62, 1.22); burnt = rnd(idx, 38)
    c = np.ones((N, N, 3))*[.30, .125, .078]*(t*(1+.09*g+.12*rough))[..., None]; c = mix(c, c*[.52, .55, .66], (burnt > .8)*1.0); c = mix(c, [.40, .24, .17], chip*.5); return mix(np.ones((N, N, 3))*[.36, .34, .305]*(1+.10*band(60, 400, 39))[..., None], c, m), h, .90-.06*m, 1.0, 1.0
def siding():  # 0.92 m, 8 laps
    ch = N/8; v = (Y % ch)/ch; g = band(8, 260, 41, -.5, 1, .12); lap = ss(0, .045, v); h = (v*7*lap+g*.35)+0; seam = ss(3, 1, np.abs((X-((Y//ch) % 3)*N/3-90) % N))*1.0; h -= seam*2.5
    c = np.ones((N, N, 3))*(.62*(1+.025*g)*(1-.55*(1-lap))*(1-.35*seam)*(1-.05*np.clip(band(2, 30, 42, -1), 0, 3)))[..., None]; return c, h, .58+.05*g, 1.3, .9
def stucco():  # 1.4 m
    a = band(20, 130, 51, -.7); b = band(100, 500, 52, -.2); d, i = vor(900, 53); h = np.maximum(a, -.5)*2.0+b*.6+ss(.45, .1, d[..., 0])*(rnd(i, 54) < .5)*1.2; return np.ones((N, N, 3))*[.56, .54, .50]*(1+.05*a+.05*b+.05*band(2, 18, 55, -1.2))[..., None], h, np.full((N, N), .93), 1.0, 1.0
def shingle():  # 1 m, 7 courses
    ch = N/7; row = np.minimum((Y//ch).astype(int), 6); bw = N/6; xs = (X+np.array([0, .37, .71, .19, .55, .87, .43])[row]*bw) % N; col = (xs//bw).astype(int) % 6; e = np.minimum(xs % bw, bw-xs % bw); v = (Y % ch)/ch; idx = row*6+col; gran = band(180, 511, 61); cut = ss(1.5, 5, e); low = rnd(idx, 62) > .5; h = v*8*(.6+.4*low)*cut+gran*.5; under = ss(0, .10, v)
    c = np.ones((N, N, 3))*[.115, .108, .102]*(rnd(idx, 63, .62, 1.32)*(1+.22*gran)*(.35+.65*under)*(.45+.55*cut))[..., None]; return c*(1+.16*band(2, 12, 64, -1))[..., None], h, .96-.03*gran, 1.1, .9
def metal():  # 1.2 m galvanised sheet, 12 ribs
    v = np.sin(X/N*2*np.pi*12); st = band(4, 200, 71, -.8, .10, 1); d, i = vor(500, 72); sp = rnd(i, 73, .85, 1.12); rust = ss(1.1, 2.2, band(6, 90, 74, -.9)); return mix(np.ones((N, N, 3))*[.42, .43, .435]*(sp*(1+.06*st))[..., None], [.20, .10, .055], rust*.7), v*9, np.clip(.46+.06*st+.35*rust, 0, 1), .6, 1.0
def bark():  # 0.6 m
    a = band(4, 34, 81, -.8, .9, 6); r = 1-np.abs(a)/1.6; f = band(40, 400, 82, -.5, .7, 2); h = np.clip(r, 0, 1)**1.6*-14+f*1.0; t = ss(-12, -1, h); return mix([.030, .023, .018], [.155, .128, .105], t)*(1+.14*f+.1*band(2, 12, 83, -1))[..., None], h, .95-.02*t, 1.1, .8
def wood():  # 1 m, 6 boards
    bw = N/6; b = np.minimum((X//bw).astype(int), 5); e = np.minimum(X % bw, bw-X % bw); g = band(10, 400, 91, -.7, 1, 25); m = ss(1, 5, e); return np.ones((N, N, 3))*[.21, .150, .098]*(rnd(b, 92, .75, 1.2)*(1+.17*g)*(.3+.7*m))[..., None], m*4+g*.5, .84+.05*g, 1.0, 1.0
def litter():  # soil under trees and in planting beds
    c, h = strokes(5200, 101, (10, 24), 9, [(96, 62, 30), (122, 78, 34), (84, 58, 36), (110, 92, 48), (70, 50, 32)], (34, 27, 20)); return c*(1+.1*band(20, 300, 102))[..., None], h*8+band(40, 400, 103), np.full((N, N), .92), .8, 1.0
def membrane():  # flat roofs, 2 m
    a = band(2, 30, 111, -1.1); g = band(150, 511, 112); s = ss(5, 2, np.abs(X-N/2)); return np.ones((N, N, 3))*[.24, .235, .225]*(1+.16*a+.10*g-.3*s)[..., None], g*.8+s*3+a, .92-.1*ss(.4, 1.5, a), .8, 1.0

# metres one texture repeat covers where the shaders use it; a scan is repeated at its own true size instead
USED = {"asphalt": (1.35, 1.35), "concrete": (1.5, 1.5), "grass": (1.6, 1.6), "brick": (.96, .64), "metal": (3.0, 2.4), "bark": (.9, .9), "wood": (1, 1), "litter": (1.1, 1.1)}

def scan(d, name, proc):
    """A photo scan, graded to the average colour, roughness and relief this surface is tuned for."""
    c0, nr0, r0 = proc; im = lambda n, m: np.asarray(Image.open(d/name/f"{n}.jpg").convert(m).resize((N, N), Image.LANCZOS), float)/255
    c = im("albedo", "RGB")**2.2; m = c.reshape(-1, 3).mean(0); c = c*(c0.reshape(-1, 3).mean(0)/m)
    n = im("normal", "RGB")*2-1; slope = lambda q: np.sqrt((q[..., :2]**2).mean()); n[..., :2] *= np.clip(slope(nr0)/slope(n), .6, 2.2); n /= np.linalg.norm(n, axis=-1, keepdims=True)
    r = im("rough", "L"); r = np.clip(r+.7*(r0.mean()-r.mean()), .05, 1); h = im("height", "L"); lo, hi = np.percentile(h, [.5, 99.5]); return c, n, im("ao", "L"), r, np.clip((h-lo)/max(hi-lo, 1e-3), 0, 1)

def library(scans):
    u8 = lambda x: (np.clip(x, 0, 1)*255+.5).astype(np.uint8); A, B, C, meta = [], [], [], {}; pins = json.loads(Path(__file__).with_name("scans.json").read_text()) if scans else {}
    for n in LAYERS:
        c, h, r, aos, ns = globals()[n](); nr = normal(h, ns); a = ao(h, .55*aos); lo, hi = np.percentile(h, [.5, 99.5]); h = np.clip((h-lo)/(hi-lo), 0, 1); src, scale = "procedural", [1, 1]
        if n in pins: c, nr, a, r, h = scan(Path(scans), n, (np.clip(c, 0, 1), nr, np.broadcast_to(r, (N, N)))); src = "polyhaven.com/a/"+pins[n]["id"]; scale = [round(u/m, 4) for u, m in zip(USED[n], pins[n]["metres"])]
        c = np.clip(c, 0, 1); mean = c.reshape(-1, 3).mean(0); meta[n] = {"mean": [round(float(v), 4) for v in mean], "rough": round(float(r.mean()), 3), "scale": scale, "source": src}
        A.append(u8(c**(1/2.2))); B.append(u8(nr*.5+.5)); C.append(u8(np.dstack([a, np.broadcast_to(r, (N, N)), h]))); print(f"{n:9s} {src:40s} mean {mean.round(3)} rough {r.mean():.2f}", flush=True)
    for nm, L, q in (("albedo", A, 93), ("normal", B, 90), ("orh", C, 88)): Image.fromarray(np.vstack(L)).save(O/f"{nm}.jpg", quality=q, subsampling=0)
    (O/"layers.json").write_text(json.dumps(meta, indent=1)+"\n")

def cloud_noise(n=64):
    """64^3 tiling volume, slices in an 8x8 sheet: R Perlin-Worley shape, G/B Worley octaves, A fine detail."""
    g = (np.stack(np.meshgrid(*[np.arange(n)]*3, indexing="ij"), -1)+.5)/n
    def wor(c, s): p = np.random.default_rng(s).random((c**3, 3)); q = np.stack(np.meshgrid(*[np.arange(c)]*3, indexing="ij"), -1).reshape(-1, 3); d = cKDTree(((q+p)/c) % 1, boxsize=1).query(g.reshape(-1, 3))[0].reshape(n, n, n)*c; return np.clip(1-d, 0, 1)
    f = np.fft.fftfreq(n)*n; k = np.sqrt(sum(a**2 for a in np.meshgrid(f, f, f, indexing="ij"))); a = np.where((k > 0) & (k < 20), np.maximum(k, 1)**-2.3, 0); pn = np.fft.ifftn(a*np.exp(2j*np.pi*np.random.default_rng(1).random((n, n, n)))).real; pn = np.clip(.5+.22*(pn-pn.mean())/pn.std(), 0, 1)
    w = [wor(c, 10+c) for c in (4, 8, 16, 22)]; fb = w[0]*.625+w[1]*.25+w[2]*.125; v = np.stack([np.clip((pn-(fb-1))/(1-(fb-1)+1e-6), 0, 1), w[0]*.6+w[1]*.4, w[1]*.6+w[2]*.4, w[2]*.55+w[3]*.45], -1)
    v = np.stack([(v[..., i]-v[..., i].min())/np.ptp(v[..., i]) for i in range(4)], -1); sh = v.reshape(8, 8, n, n, 4).transpose(0, 2, 1, 3, 4).reshape(8*n, 8*n, 4); Image.fromarray((sh*255).astype(np.uint8), "RGBA").save(O/"cloud_noise.png")

def rooms():
    """Emissive interior maps, 4x4: rows 0-1 homes, rows 2-3 shops. RGB = the lit back wall as seen from the street."""
    r = np.random.default_rng(5); s = 256; good = lambda: tuple(int(v) for v in (lambda c: c.mean()+(c-c.mean())*.42)(r.integers(35, 220, 3))); A = Image.new("RGB", (s*4, s*4))
    for k in range(16):
        shop = k >= 8; wall = [(196, 170, 130), (170, 178, 176), (190, 150, 120), (205, 196, 176), (150, 160, 140), (200, 180, 160)][r.integers(6)] if not shop else (214, 212, 202); im = Image.new("RGB", (s, s), wall); d = ImageDraw.Draw(im); q = lambda c, f: tuple(int(v*f) for v in c)
        if not shop:
            d.rectangle((0, 206, s, s), fill=q(wall, .45)); d.rectangle((0, 200, s, 206), fill=(225, 220, 210)); x = int(r.integers(16, 120)); d.rectangle((x, 60, x+int(r.integers(40, 80)), 118), fill=tuple(int(v) for v in r.integers(40, 170, 3)), outline=(60, 45, 30), width=4)
            if k % 3 == 0: d.rectangle((150, 70, 236, 206), fill=(92, 62, 40)); [d.rectangle((156+j*11, 78+i*32, 164+j*11, 104+i*32), fill=tuple(int(v) for v in r.integers(50, 200, 3))) for i in range(4) for j in range(7)]
            elif k % 3 == 1: d.rounded_rectangle((60, 150, 220, 218), 14, fill=tuple(int(v) for v in r.integers(50, 130, 3))); d.rounded_rectangle((66, 160, 212, 186), 8, fill=tuple(int(v) for v in r.integers(80, 150, 3)))
            else: d.rectangle((40, 136, 216, 142), fill=(230, 225, 215)); d.rectangle((40, 142, 216, 206), fill=(150, 120, 90)); [d.rectangle((44+j*43, 52, 82+j*43, 106), fill=(170, 140, 106), outline=(110, 85, 60)) for j in range(4)]
            lx = int(r.integers(30, 220)); g = Image.new("L", (s, s), 0); ImageDraw.Draw(g).ellipse((lx-70, 40, lx+70, 190), fill=255); g = g.filter(ImageFilter.GaussianBlur(34)); im = Image.composite(im, im.point(lambda v: int(v*.38)), g); d = ImageDraw.Draw(im); d.polygon([(lx-14, 96), (lx+14, 96), (lx+20, 122), (lx-20, 122)], fill=(255, 236, 190))
        else:
            d.rectangle((0, 0, s, 34), fill=(238, 240, 240)); [d.rectangle((20+j*80, 10, 76+j*80, 18), fill=(255, 255, 255)) for j in range(3)]
            for i in range(4):
                y = 62+i*44; d.rectangle((6, y+30, 250, y+34), fill=(120, 118, 112)); x = 8
                while x < 244: w = int(r.integers(7, 17)); hh = int(r.integers(14, 29)); d.rectangle((x, y+30-hh, min(248, x+w-2), y+29), fill=good()); x += w
            if k % 2: x = int(r.integers(20, 130)); d.rectangle((x, 156, x+100, 236), fill=(110, 82, 58)); d.rectangle((x-4, 150, x+104, 158), fill=(196, 190, 178))
            else: d.rectangle((150, 50, 246, 236), fill=(205, 226, 236)); [d.rectangle((158+j*14, 66+i*40, 168+j*14, 92+i*40), fill=good()) for i in range(4) for j in range(6)]
        A.paste(im.filter(ImageFilter.GaussianBlur(.8)), ((k % 4)*s, (k//4)*s))
    A.save(O/"rooms.png", optimize=True)

def puffs():
    """8x8 looping-free smoke flip-book, 128 px cells. RG normal for lighting, B density detail, A coverage."""
    n = 128; c = (np.arange(n)+.5)/n*2-1; x, y = np.meshgrid(c, c); R = np.hypot(x, y); sheet = np.zeros((n*8, n*8, 4)); f = np.fft.fftfreq(n)*n; k = np.hypot(*np.meshgrid(f, f)); r = np.random.default_rng(3); sp = [np.where((k > 1) & (k < 40), np.maximum(k, 1)**-1.75, 0)*np.exp(2j*np.pi*r.random((n, n))) for _ in range(3)]
    for t in range(64):
        u = t/63; p = lambda q, a: np.fft.ifft2(sp[q]*np.exp(1j*a*k*.10)).real; z = p(0, u*9)+.5*p(1, -u*14); z = (z-z.mean())/z.std(); h = np.clip(1-(R/(.62+.30*u))**2, 0, 1)**.5; d = np.clip(h*(1.05+.42*z)-.42-.25*u, 0, 1); d = gaussian_filter(d, .8); d *= ss(1, .80, R); hh = gaussian_filter(h*22+z*3.2, 1.2); gy, gx = np.gradient(hh); nn = np.stack([-gx, gy, np.ones_like(gx)*1.2], -1); nn /= np.linalg.norm(nn, axis=-1, keepdims=True)
        a, b = divmod(t, 8); sheet[a*n:a*n+n, b*n:b*n+n] = np.dstack([nn[..., 0]*.5+.5, nn[..., 1]*.5+.5, np.clip(.5+.2*z, 0, 1), np.clip(d*1.5, 0, 1)])
    Image.fromarray((sheet*255).astype(np.uint8), "RGBA").save(O/"puff.png", optimize=True)

if __name__ == "__main__":
    a = argparse.ArgumentParser(); a.add_argument("--scans"); a = a.parse_args(); library(a.scans); cloud_noise(); rooms(); puffs(); print({p.name: p.stat().st_size//1024 for p in O.glob("*.*g")}, "KB")
