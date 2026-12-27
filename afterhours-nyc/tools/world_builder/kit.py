"""Building kit: small parts placed on and around each building, drawn as GPU instances.

Rows are (x, y, z, yaw, scale, variant) with y absolute; `yaw` points a part's +z along the
outward wall normal. Door and shop-bay positions repeat the layout maths of facade.gdshader.
Everything is illustrative: no source describes these parts for a given building."""
import math
import numpy as np
from collections import defaultdict
from shapely.geometry import LineString, Point
from shapely.geometry.polygon import orient
from . import buildings as B

def dress(p, I, base, wall, geo, free, rng):
    """free(x, z, r): True when a disc of radius r is clear of paving, water and other buildings."""
    p = orient(p.simplify(.12), 1.0)   # the same outline as buildings.build: the outward side of a wall depends on it
    R = defaultdict(list); st = I["style"]; house = st in B.HOUSES; c = np.asarray(p.exterior.coords); eave = geo["eave"]; top = base+eave; floors = geo["floors"]; seed = I["seed"]
    def put(kind, q, y, n, s=1., v=0): R[kind].append((float(q[0]), float(y), float(q[1]), math.atan2(n[0], n[1]), float(s), int(v)))
    side = []; front = []
    for a, b in zip(c[:-1], c[1:]):
        d = b-a; L = float(np.hypot(*d))
        if L < 1.0: continue
        n = np.array([d[1], -d[0]])/L; kind = wall(a, b, n, L, st); U = lambda u: b+(a-b)*(u/L)   # u runs the way the shader's UV.x does
        if kind == B.FRONT and st != B.GARAGE:
            pitch = 1.6 if st == B.OFFICE else 7.0 if st == B.WAREHOUSE else 2.7 if house else 2.5; cols = max(1, math.floor((L-.7)/pitch)); cw = (L-.5)/cols; u = .25+(math.floor(cols*.5)+.5)*cw
            if L > 1.7: put("stoop", U(u)+n*.02, base-.02, n, v=seed % 2)
            if house and L > 4 and eave > 2.55 and seed % 5 < 3: 
                deep = eave > 3.6 and seed % 2 and free(*(U(u)+n*1.25), 1.15)
                put("porch_deep" if deep else "porch", U(u)+n*(.06 if deep else .02), base, n, v=seed % 4)
            if st in (B.APARTMENT, B.MIXED_BRICK, B.INSTITUTION) and L > 3.5 and eave/floors > 3.1 and seed % 3: put("canopy", U(u)+n*.03, base+2.42, n, v=seed % 8)
            if house:
                for i in range(cols):
                    for k in (-.55, .55):
                        x = .25+(i+.5)*cw+k*cw*.5; q = U(x)+n*(.62+.15*rng.random())
                        if abs(x-u) > 1.35 and rng.random() < .55 and free(*q, .3): put("shrub", q, base-.06, n, .55+.5*rng.random(), rng.integers(0, 8))
            front.append((a, b, n, L))
        elif kind == B.SHOP:
            m = max(1, math.floor(L/6.5+.5)); bay = L/m; fh = eave/floors; fascia = min(fh-.12, 3.5)
            for i in range(m):
                if rng.random() < .42: put("awning", U((i+.5)*bay)+n*.03, base+fascia-.93, n, bay-.5, rng.integers(0, 8))
        if not house and st != B.GARAGE and not geo["pitched"] and kind in (B.SHOP, B.FRONT) and L > 2:   # the top of a street front, whose parapet is half a metre above the roof: a moulded cornice on some brick blocks, else a metal roof edge
            if st == B.MIXED_BRICK and seed % 2:
                m = max(1, round(L))
                for i in range(m): put("cornice", U((i+.5)*L/m), top+.25, n, L/m)
            else: put("coping", U(L/2), top+.30, n, L)
        if house and kind not in (B.FRONT, B.SHOP) and L > 4 and kind != B.BLANK: side.append((a, b, n, L))
        if (house or st in (B.MIXED_BRICK, B.STRIP, B.APARTMENT)) and L > 3.5 and kind != B.BLANK:
            for u in ([.16, L-.16] if kind == B.FRONT and house else [.2] if rng.random() < .5 else []): put("pipe", U(u)+n*.05, base, n, eave+(.0 if house else .1))
        if kind in (B.WINDOWS, B.BLANK) and st in (B.MIXED_BRICK, B.STRIP) and L > 5 and rng.random() < .35: put("meter", U(1.0+rng.random()*(L-2))+n*.01, base+1.45, n)
    if house and side:
        a, b, n, L = side[int(rng.integers(0, len(side)))]
        for kind, u, off, r, pr in (("meter", 1.1, .01, .0, .8), ("cond", L*.62, .62, .45, .55), ("bin", L*.2, .45, .32, .5), ("bin", L*.2+.72, .45, .32, .3)):
            q = b+(a-b)*(u/L)+n*off
            if rng.random() < pr and (r == 0 or free(*q, r)): put(kind, q, base+1.45 if kind == "meter" else base-.06, n, v=rng.integers(0, 3))
    if house and front and seed % 7 < 3:   # side-yard fence continues the line of the front wall
        a, b, n, L = max(front, key=lambda f: f[3]); t = (b-a)/L
        for o, d in ((b, t), (a, -t)):
            for i in range(3):
                q = o+d*(1.20+i*2.0)-n*.5; seg = [o+d*(.22+i*2.0)-n*.5, o+d*(2.18+i*2.0)-n*.5]
                if not all(free(*w, .15) for w in (q, *seg)): break
                put("fence", q, base-.08, n, v=seed % 2)
    for x, y, z, yaw, L in geo["gutters"]: R["gutter"].append((x, y, z, yaw, L, 0))
    if house and geo["ridge"] and seed % 9 < 5:
        x, y, z, yaw = geo["ridge"]; R["chimney"].append((x, y-1.5, z, yaw, 1., seed % 2))
    if not house and st != B.GARAGE and p.area > 60 and not geo["pitched"]:
        inner = p.buffer(-1.9); x0, z0, x1, z1 = p.bounds; ang = math.atan2(*(c[1]-c[0])); used = []
        for kind, want, gap in (("hvac", min(7, 1+int(p.area/260)), 4.2), ("vent", min(8, 1+int(p.area/140)), 1.8)):
            for _ in range(want*6):
                if want <= 0 or inner.is_empty: break
                x, z = x0+rng.random()*(x1-x0), z0+rng.random()*(z1-z0)
                if inner.contains(Point(x, z)) and all(math.hypot(x-u, z-w) > gap for u, w in used): used.append((x, z)); want -= 1; R[kind].append((x, top, z, ang, 1., int(rng.integers(0, 4))))
    return R

def street(main, mask, clear, rng, offset_pt):
    """Manhole covers along each street and drain grates at the kerb: (x, z, yaw, scale, variant, "road")."""
    R = defaultdict(list)
    for e in main:
        g, w = e["g"], e["w"]; d = 9+rng.random()*20
        while d < g.length-6:
            x, z, yaw, t = offset_pt(g, d, (-.18 if rng.random() < .5 else .22)*w)
            if clear(x, z): R["manhole"].append((x, z, yaw+rng.random()*6.28, 1, int(rng.integers(0, 2)), "road"))
            for sd in (1, -1):
                x, z, yaw, t = offset_pt(g, d+6, sd*(w/2-.36))
                if rng.random() < .5 and clear(x, z): R["drain"].append((x, z, yaw, 1, 0, "road"))
            d += 38+rng.random()*34
    return R
