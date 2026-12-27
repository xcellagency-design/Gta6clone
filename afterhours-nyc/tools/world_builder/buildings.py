"""Building classification, height resolution with provenance, wall and roof meshes."""
import math, numpy as np, shapely
from shapely import affinity
from shapely.geometry import Point, Polygon, LineString
from shapely.geometry.polygon import orient
from .geom import triangulate, polys

# style ids are shared with game/shaders/facade.gdshader: change both together
VINYL, BRICK_HOUSE, STUCCO_HOUSE, MIXED_BRICK, STRIP, INSTITUTION, WAREHOUSE, GARAGE, APARTMENT, OFFICE = range(10)
STYLE_NAMES = ["vinyl house", "brick house", "stucco house", "mixed-use brick", "strip commercial", "institutional", "warehouse", "garage", "apartment", "office"]
HOUSES = (VINYL, BRICK_HOUSE, STUCCO_HOUSE)
# wall kinds
BLANK, WINDOWS, SHOP, FRONT = range(4)

def height_of(b, neighbours, rng, roof=None):
    """Directive hierarchy: aerial laser fit > documented tag > documented floors > model-derived > neighbourhood estimate."""
    if roof: return roof["e"] + roof["r"], "lidar" if roof["q"] >= .5 else "lidar_approximate"
    hs = [s for s in b.get("sources", []) if s.get("property") == "/properties/height"]
    if "height" in b and not hs: return float(b["height"]), "documented"
    if b.get("num_floors"): return 3.2 * b["num_floors"] + 0.8, "documented"
    if "height" in b: return float(b["height"]), "derived"
    base = float(np.median(neighbours)) if len(neighbours) else 5.5
    return base * (0.92 + 0.16 * rng.random()), "estimated"

def classify(poly, b, h, n_places, road_d, road_cls, rng, pitched=None):
    """pitched: what the survey saw, None if this building was not measured."""
    a, cls, sub = poly.area, b.get("class"), b.get("subtype")
    if cls in ("garage", "garages") or (a < 45 and cls is None) or sub == "outbuilding": return GARAGE
    if sub in ("education", "religious", "civic", "medical") or cls == "school": return INSTITUTION
    if cls == "apartments": return APARTMENT
    if cls == "house" or (sub == "residential" and a < 260): return VINYL if (r := rng.random()) < .58 else BRICK_HOUSE if r < .82 else STUCCO_HOUSE
    if n_places >= 1 and a < 3000:
        return MIXED_BRICK if h > 6.2 else STRIP
    if a > 2200: return WAREHOUSE if h < 9 else OFFICE
    if road_cls in ("primary", "secondary", "trunk") and road_d < 25 and a > 90: return MIXED_BRICK if h > 6.2 else STRIP
    if pitched and a > 420: return INSTITUTION   # halls and churches, not sheds
    if pitched is False and road_cls == "residential" and a > 230: return APARTMENT if h > 5.4 else STRIP
    if a < 230 or pitched: return VINYL if (r := rng.random()) < .58 else BRICK_HOUSE if r < .82 else STUCCO_HOUSE
    return OFFICE if h > 9 else APARTMENT if sub == "residential" else WAREHOUSE if rng.random() < .5 else STRIP

def rect_decompose(poly, limit=4):
    """Greedy cover of a near-rectilinear footprint by its largest inscribed rectangles.
    Returns (angle, origin, [(x0,z0,x1,z1), ...]) in the footprint's own frame, or None if it does not fit well."""
    mrr = poly.minimum_rotated_rectangle
    if mrr.geom_type != "Polygon": return None
    c = np.asarray(mrr.exterior.coords); e = c[1] - c[0]; ang = math.degrees(math.atan2(e[1], e[0])); o = poly.centroid
    q = affinity.rotate(poly, -ang, origin=o).buffer(0)
    pts = np.asarray(q.exterior.coords)[:-1]
    def snap(v):
        v = np.sort(v); out = [v[0]]
        for t in v[1:]:
            if t - out[-1] > .6: out.append(t)
        return np.array(out)
    xs, zs = snap(pts[:, 0]), snap(pts[:, 1])
    if len(xs) > 14 or len(zs) > 14 or len(xs) < 2 or len(zs) < 2: return None
    cx, cz = (xs[1:]+xs[:-1])/2, (zs[1:]+zs[:-1])/2
    X, Z = np.meshgrid(cx, cz); full = shapely.contains_xy(q, X, Z); left = full.copy(); rects = []
    while left.any() and len(rects) < limit:
        best = None
        for j0 in range(len(cz)):
            for i0 in range(len(cx)):
                if not full[j0, i0]: continue
                i1max = len(cx)
                for j1 in range(j0, len(cz)):
                    i1 = i0
                    while i1 < i1max and full[j1, i1]: i1 += 1
                    i1max = i1
                    if i1max == i0: break
                    new = left[j0:j1+1, i0:i1max].sum()
                    if new == 0: continue
                    ar = (xs[i1max]-xs[i0])*(zs[j1+1]-zs[j0])
                    if best is None or ar > best[0]: best = (ar, i0, j0, i1max, j1+1)
        if best is None: break
        _, i0, j0, i1, j1 = best; left[j0:j1, i0:i1] = False; rects.append((xs[i0], zs[j0], xs[i1], zs[j1]))
    cover = shapely.union_all([shapely.box(*r) for r in rects])
    if cover.symmetric_difference(q).area > .22 * q.area: return None
    return ang, o, rects

def pack565(c):
    """Linear reflectance -> two bytes (as 0..1) holding a 5-6-5 sRGB colour for roof.gdshader; never (0, 0), which means unknown."""
    r, g, b = (12.92*v if v <= .0031308 else 1.055*v**(1/2.4)-.055 for v in c); k = max(1, round(r*31) << 11 | round(g*63) << 5 | round(b*31)); return (k >> 8)/255, (k & 255)/255

def build(q, roof, solid, poly, base, h, style, seed, ctx, far=False, fit=None):
    """Append one building. base = ground elevation, h = roof apex height above ground (gabled) or parapet top.
    fit = measured roof section (see tools/gis/measure_buildings.py); without it the shape follows the style."""
    poly = orient(poly.simplify(.9 if far else .12), 1.0)
    if poly.is_empty or poly.geom_type != "Polygon" or poly.area < 6: return None
    rs = seed / 255.0; pitched = style in HOUSES or (style == GARAGE and poly.area < 60)
    if fit: pitched = fit["s"] != "flat"
    dec = rect_decompose(poly, 1 if far else 4) if pitched else None
    if fit and pitched and not dec:
        m = poly.minimum_rotated_rectangle; e = np.asarray(m.exterior.coords) if m.geom_type == "Polygon" else None
        if e is not None and poly.area > .7*m.area: a = math.degrees(math.atan2(*(e[1]-e[0])[::-1])); dec = (a, poly.centroid, [affinity.rotate(m, -a, origin=poly.centroid).bounds])
    if fit and pitched and dec: rise, eave = fit["r"], max(fit["e"], 1.9)
    elif fit: rise, eave = 0, max(fit["e"] + fit["r"]*.5, 1.9)
    elif pitched and dec:
        short = min(dec[2][0][2]-dec[2][0][0], dec[2][0][3]-dec[2][0][1]); rise = min(short*.5*(.55 + .25*((seed*37 % 97)/97)), h*.45); eave = max(h - rise, 2.3)
    else: rise, eave = 0, max(h, 2.6)
    floors = max(1, min(40, round(eave / (3.4 if style not in HOUSES else 2.8))))
    y0, y1 = base - .6, base + eave; pc = np.asarray(poly.exterior.coords)
    for a, b in zip(pc[:-1], pc[1:]):
        d = b - a; L = float(np.hypot(*d))
        if L < .05: continue
        # positive signed area in (x,z) runs clockwise seen from above, so outward is (dz,-dx)
        n = np.array([d[1], -d[0]]) / L; kind = BLANK if far else ctx["wall"](a, b, n, L, style)
        if kind == SHOP and "tenants" in ctx:   # one quad per bay, so each can carry its own sign: kind 4 + sign index
            m = max(1, math.floor(L/6.5+.5)); top = y1 + (0 if pitched and dec else .5); w = L/m
            for i, sign in enumerate(ctx["tenants"](a, b, L, m)):
                u, v = b+(a-b)*(i/m), b+(a-b)*((i+1)/m); q.quad((u[0], y0, u[1]), (u[0], top, u[1]), (v[0], top, v[1]), (v[0], y0, v[1]), (n[0], 0, n[1]), [(0, y0-base), (0, top-base), (w, top-base), (w, y0-base)], (w, eave), (style/255, rs, floors/255, (4+(sign if sign is not None else (seed*7+i*11) % 32))/255))   # no known tenant: any general shop
            if solid is not None: solid.quad((b[0], y0, b[1]), (b[0], top, b[1]), (a[0], top, a[1]), (a[0], y0, a[1]), (n[0], 0, n[1]), [(0, 0)]*4)
            continue
        col = (style/255, rs, floors/255, kind/255); top = y1 + (0 if pitched and dec else .5)
        q.quad((b[0], y0, b[1]), (b[0], top, b[1]), (a[0], top, a[1]), (a[0], y0, a[1]), (n[0], 0, n[1]),
               [(0, y0-base), (0, top-base), (L, top-base), (L, y0-base)], (L, eave), col)
        if solid is not None: solid.quad((b[0], y0, b[1]), (b[0], top, b[1]), (a[0], top, a[1]), (a[0], y0, a[1]), (n[0], 0, n[1]), [(0, 0)]*4)
    rc = (style/255, rs, *(pack565(ctx["roof"]) if ctx.get("roof") else (0, 0))); geo = {"eave": float(eave), "floors": floors, "pitched": bool(pitched and dec), "gutters": [], "ridge": None}
    if not (pitched and dec):
        for p in polys(poly):
            t = triangulate(p)
            if t: roof.poly(t[0], t[1], y1 + (0 if not far else .5), rc)
        return geo
    ang, o, rects = dec; ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang)); W = lambda x, z: (o.x + (x-o.x)*ca - (z-o.y)*sa, o.y + (x-o.x)*sa + (z-o.y)*ca)
    ov = .32 if not far else .1
    for k, (x0, z0, x1, z1) in enumerate(rects):
        w, d = x1-x0, z1-z0; along_x = w >= d if not fit or fit["s"] == "hip" or k else abs(math.cos(math.radians(fit["a"]-ang))) > .7071; s = d if along_x else w; s0 = s if k == 0 else s0; r = rise * min(1, s / max(.1, s0))
        yb = y1; hip = fit["s"] == "hip" and k == 0 if fit else (seed % 3 == 0) and k == 0 and max(w, d) > s*1.15; sl = r / (s/2); yo = yb - ov*sl
        def P(u, v, y):  # u along the ridge, v across
            x, z = (x0+u, z0+v) if along_x else (x0+v, z0+u); X, Z = W(x, z); return (X, y, Z)
        Lr = w if along_x else d; hi = s/2 if hip else 0
        for side in (0, 1):
            ev = -ov if side == 0 else s+ov; a_, b_ = P(-ov, ev, yo), P(Lr+ov, ev, yo); c_, d_ = P(Lr+ov-hi if hip else Lr+ov, s/2, yb+r), P(hi-ov if hip else -ov, s/2, yb+r)
            n = np.cross(np.subtract(b_, a_), np.subtract(d_, a_)); n = n/np.linalg.norm(n); n = n if n[1] > 0 else -n
            g0, g1 = P(-ov, ev, yo), P(Lr+ov, ev, yo); inw = np.subtract(P(Lr/2, s/2, yo), P(Lr/2, ev, yo)); geo["gutters"].append(((g0[0]+g1[0])/2, yo, (g0[2]+g1[2])/2, math.atan2(-inw[0], -inw[2]), Lr+2*ov))
            sl_len = math.hypot(s/2+ov, r+ov*sl); uv = [(0, 0), (0, sl_len), (Lr, sl_len), (Lr, 0)]
            v = [a_, d_, c_, b_]
            if np.dot(np.cross(np.subtract(v[1], v[0]), np.subtract(v[2], v[0])), n) > 0: v = v[::-1]; uv = uv[::-1]
            roof.quad(*v, tuple(n), uv, (1, 0), rc)
        if k == 0: a_, b_ = P(Lr*(.30 if seed % 2 else .68), s*.5+min(.5, s*.12), yb+r), P(Lr, s*.5+min(.5, s*.12), yb+r); geo["ridge"] = (a_[0], a_[1], a_[2], math.atan2(b_[0]-a_[0], b_[2]-a_[2]))
        for e in (0, 1):
            ue = 0 if e == 0 else Lr
            if hip:
                uo = -ov if e == 0 else Lr+ov; ur = hi-ov if e == 0 else Lr-hi+ov
                v = [P(uo, -ov, yo), P(ur, s/2, yb+r), P(uo, s+ov, yo)]; uv = [(0, 0), (s/2, s*.6), (s, 0)]
                n = np.cross(np.subtract(v[1], v[0]), np.subtract(v[2], v[0])); n /= np.linalg.norm(n)
                if n[1] > 0: v = v[::-1]
                else: n = -n
                roof.tri(*v, tuple(n), uv, (1, 0), rc)
            else:
                v = [P(ue, 0, yb), P(ue, s/2, yb+r), P(ue, s, yb)]; cen = P(Lr/2, s/2, yb); n = np.cross(np.subtract(v[1], v[0]), np.subtract(v[2], v[0])); n /= np.linalg.norm(n)
                uv = [(0, eave), (s/2, eave+r), (s, eave)]
                if np.dot(n, np.subtract(v[0], cen)) > 0: v = v[::-1]; uv = uv[::-1]
                else: n = -n
                q.tri(*v, tuple(n), uv, (s, eave), (style/255, rs, floors/255, BLANK/255))
    return geo
