#!/usr/bin/env python3
"""Original tileable textures, synthesised from noise. No photographs, no third-party images."""
import numpy as np
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter
O = Path("assets/textures"); O.mkdir(parents=True, exist_ok=True); N = 1024; R = np.random.default_rng(1138)
def band(lo, hi, seed, slope=0.0):
    r = np.random.default_rng(seed); f = np.fft.fftfreq(N)*N; k = np.hypot(*np.meshgrid(f, f)); a = np.where((k >= lo) & (k <= hi), np.maximum(k, 1)**slope, 0)
    x = np.fft.ifft2(a*np.exp(2j*np.pi*r.random((N, N)))).real; return (x-x.mean())/x.std()
u8 = lambda x: (np.clip(x, 0, 1)*255+.5).astype(np.uint8)
def normal(h, s):
    dx = (np.roll(h, -1, 1)-np.roll(h, 1, 1))*s; dy = (np.roll(h, -1, 0)-np.roll(h, 1, 0))*s; n = np.stack([-dx, dy, np.ones_like(h)], -1); return n/np.linalg.norm(n, axis=-1, keepdims=True)*.5+.5
def worley(n, seed, nth=0):
    r = np.random.default_rng(seed); p = r.random((n, 2))*N; best = np.full((3, N, N), 1e9); Y, X = np.mgrid[0:N, 0:N]
    for q in p:
        dx = np.abs(X-q[0]); dy = np.abs(Y-q[1]); d = np.hypot(np.minimum(dx, N-dx), np.minimum(dy, N-dy)); best = np.sort(np.concatenate([best, d[None]]), 0)[:3]
    return best
# noise: R broad fBm, G fine fBm, B crack network, A white
w = worley(46, 5); edge = w[1]-w[0]; warp = band(4, 60, 9, -1.2)*5; ii = (np.arange(N)[:, None]+warp.astype(int)) % N; jj = (np.arange(N)[None]+np.roll(warp, 300, 0).astype(int)) % N; crack = np.clip(1-edge[ii, jj]/2.2, 0, 1)
Image.fromarray(np.dstack([u8(.5+.2*band(1, 24, 1, -1.4)), u8(.5+.2*band(8, 256, 2, -1.0)), u8(crack), u8(R.random((N, N)))]), "RGBA").save(O/"noise.png")
# asphalt: normal + aggregate brightness (tile = 2 m)
g = worley(900, 6); stone = np.clip(1-g[0]/14, 0, 1)**.7; tone = np.random.default_rng(3).random(900); fine = band(60, 420, 4, -.2); h = stone*.8+fine*.10
n = normal(h, 1.1); Image.fromarray(np.dstack([u8(n[..., 0]), u8(n[..., 1]), u8(.5+.16*fine+.35*(stone-.5)), u8(stone)]), "RGBA").save(O/"asphalt.png")
# brick: 8 courses x 4 bricks per 0.96 x 0.64 m; RG normal, B tone per brick, A mortar mask
Y, X = np.mgrid[0:N, 0:N]; ch, bw = N/8, N/4; row = (Y//ch).astype(int); xs = (X+(row % 2)*bw/2) % N; col = (xs//bw).astype(int); fx = np.minimum(xs % bw, bw-xs % bw); fy = np.minimum(Y % ch, ch-Y % ch); m = np.clip((np.minimum(fx, fy)-5+band(20, 200, 7, -.5)*1.3)/5, 0, 1); t = np.random.default_rng(8).random((8, 4))[row, col]
n = normal(m*2.2+band(40, 300, 11, -.4)*.16*m, .8); Image.fromarray(np.dstack([u8(n[..., 0]), u8(n[..., 1]), u8(t*.8+.1+.07*band(10, 200, 12, -.5)), u8(m)]), "RGBA").save(O/"brick.png")
# shingles: 6 courses per 0.9 m
ch, bw = N/6, N/5; row = (Y//ch).astype(int); xs = (X+(row*37 % 5)*bw*.31) % N; col = (xs//bw).astype(int); e = np.minimum(np.minimum(xs % bw, bw-xs % bw)/4, 1); v = (Y % ch)/ch; gr = band(80, 480, 14); t = np.random.default_rng(9).random((6, 5))[row, col]; h = v*3*e+gr*.12; n = normal(h, .7); Image.fromarray(np.dstack([u8(n[..., 0]), u8(n[..., 1]), u8(.25+.45*t+.1*gr), u8(np.clip(e*np.clip(v*8, .3, 1), 0, 1))]), "RGBA").save(O/"shingle.png")
# fictional shop signs, 4 x 8 atlas. All names invented.
names = ["CORNER DELI", "NIGHT OWL DINER", "LUCKY 7 LAUNDROMAT", "SAL & SONS TIRE", "GOLDEN WOK", "AVENUE PHARMACY", "BLUE LINE BARBER", "EZ CHECK CASHING", "HARBOR SEAFOOD", "MIKE'S AUTO GLASS", "NAILS ON CENTRAL", "PIZZERIA AMATO", "FIRST STOP LIQUOR", "PARKWAY HARDWARE", "SUNRISE BAGELS", "KINGFISHER TAX",
 "ROYAL FABRICS", "DOLLAR JUNCTION", "TAQUERIA EL FARO", "STAR CLEANERS", "ISLAND MUFFLER", "VILLAGE FLORIST", "CEDAR DENTAL", "PHONE DOCTOR", "BAY RIDGE BAKERY", "JADE GARDEN", "TOP CUT MEATS", "UNITY TRAVEL", "OPEN 24 HOURS", "LENNOX OPTICAL", "GRAND FURNITURE", "BYTE REPAIR"]
pal = [((150, 28, 24), (250, 240, 215)), ((18, 42, 84), (245, 235, 200)), ((230, 226, 214), (150, 25, 25)), ((22, 78, 52), (245, 240, 220)), ((28, 28, 30), (245, 190, 60)), ((226, 180, 40), (30, 24, 20)), ((232, 230, 224), (20, 60, 120)), ((70, 26, 60), (240, 230, 235))]
fonts = [f for f in ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf") if Path(f).exists()]
W, H = 512, 128; A = Image.new("RGB", (W*4, H*8))
for i, s in enumerate(names):
    bg, fg = pal[(i*5) % 8]; im = Image.new("RGB", (W, H), bg); d = ImageDraw.Draw(im); size = 84
    while True:
        f = ImageFont.truetype(fonts[i % len(fonts)], size); b = d.textbbox((0, 0), s, font=f)
        if b[2]-b[0] < W-44: break
        size -= 2
    d.rectangle((5, 5, W-6, H-6), outline=fg, width=3); d.text(((W-b[2]-b[0])/2, (H-b[3]-b[1])/2), s, font=f, fill=fg); A.paste(im, ((i % 4)*W, (i//4)*H))
A.save(O/"signs.png", optimize=True); print({p.name: p.stat().st_size for p in O.glob("*.png")})
# leaf cluster cards: two 512 px cells, RGB tint + alpha
def leaves():
    im = Image.new("RGBA", (2048, 1024), (52, 66, 28, 0)); d = ImageDraw.Draw(im); r = np.random.default_rng(77)
    for c in range(2):
        for i in range(520):
            a, q = r.random()*2*np.pi, r.random()**.6*430; x, y = 512+1024*c+np.cos(a)*q, 512+np.sin(a)*q; t = r.random()*2*np.pi; L, w = 40+r.random()*34, 13+r.random()*9; s = .55+.6*r.random(); u = np.array([np.cos(t), np.sin(t)]); n = np.array([-u[1], u[0]])
            pts = [tuple(np.array([x, y])+u*L*p+n*w*k) for p, k in ((-1, 0), (-.4, .8), (.2, 1), (1, 0), (.2, -1), (-.4, -.8))]; d.polygon(pts, fill=(int(88*s), int((104+r.random()*22)*s), int(42*s), 255))
    im = im.resize((1024, 512), Image.LANCZOS); im.save(O/"leaves.png")
leaves()
