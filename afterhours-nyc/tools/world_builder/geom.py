"""Terrain, polygon tiling and triangulation helpers.

Local frame: x east, y up, z SOUTH (Godot: north is -z). 1 unit = 1 metre.
All 2D shapely geometry in the builder uses (x, z).
"""
import numpy as np, mapbox_earcut as earcut, shapely
from shapely.geometry import Polygon

TILE = 16.0

class Terrain:
    """Bilinear height field on a 16 m lattice shared by every mesh and the runtime fallback."""
    def __init__(self, x0, z0, grid): self.x0, self.z0, self.g = x0, z0, grid
    def h(self, x, z):
        x = np.asarray(x, float); z = np.asarray(z, float)
        u = np.clip((x - self.x0) / TILE, 0, self.g.shape[1] - 1.001); v = np.clip((z - self.z0) / TILE, 0, self.g.shape[0] - 1.001)
        i = u.astype(int); j = v.astype(int); a = u - i; b = v - j; g = self.g
        return (g[j, i]*(1-a) + g[j, i+1]*a)*(1-b) + (g[j+1, i]*(1-a) + g[j+1, i+1]*a)*b
    def normal(self, x, z, e=4.0):
        dx = (self.h(x+e, z) - self.h(x-e, z)) / (2*e); dz = (self.h(x, z+e) - self.h(x, z-e)) / (2*e)
        n = np.stack([-dx, np.ones_like(dx), -dz], -1); return n / np.linalg.norm(n, axis=-1, keepdims=True)

def polys(g):
    if g is None or g.is_empty: return []
    if g.geom_type == "Polygon": return [g]
    if hasattr(g, "geoms"): return [p for q in g.geoms for p in polys(q)]
    return []

def lines(g):
    if g is None or g.is_empty: return []
    if g.geom_type in ("LineString", "LinearRing"): return [g]
    if hasattr(g, "geoms"): return [p for q in g.geoms for p in lines(q)]
    return []

def triangulate(p):
    """-> (n,2) vertices, (m,3) indices wound so the face looks up (+y) in Godot (clockwise front)."""
    rings = [np.asarray(p.exterior.coords)[:-1, :2]] + [np.asarray(r.coords)[:-1, :2] for r in p.interiors]
    rings = [r for r in rings if len(r) >= 3]
    if not rings: return None
    v = np.concatenate(rings); ends = np.cumsum([len(r) for r in rings]).astype(np.uint32)
    t = earcut.triangulate_float64(v, ends).reshape(-1, 3).astype(np.int64)
    if len(t) == 0: return None
    a, b, c = v[t[:, 0]], v[t[:, 1]], v[t[:, 2]]
    # (x,z): positive 2D cross means right-handed normal is -y, i.e. clockwise seen from above = Godot front up
    cr = (b[:, 0]-a[:, 0])*(c[:, 1]-a[:, 1]) - (b[:, 1]-a[:, 1])*(c[:, 0]-a[:, 0])
    t[cr < 0] = t[cr < 0][:, ::-1]
    return v, t[np.abs(cr) > 1e-7]

def surface(geom, box, terr, lift):
    """Tile a 2D region to the terrain lattice and triangulate it. Returns pos (absolute), idx."""
    P, I, n = [], [], 0; x0, z0, x1, z1 = box
    g = shapely.clip_by_rect(geom, x0, z0, x1, z1)
    if g.is_empty: return np.zeros((0, 3)), np.zeros((0, 3), int)
    xs = np.arange(x0, x1 - 1e-6, TILE); zs = np.arange(z0, z1 - 1e-6, TILE)
    for zt in zs:
        row = shapely.clip_by_rect(g, x0, zt, x1, zt + TILE)
        if row.is_empty: continue
        for xt in xs:
            for p in polys(shapely.clip_by_rect(row, xt, zt, xt + TILE, zt + TILE)):
                if p.area < 1e-3: continue
                r = triangulate(p)
                if r is None: continue
                v, t = r; P.append(np.column_stack([v[:, 0], terr.h(v[:, 0], v[:, 1]) + lift, v[:, 1]])); I.append(t + n); n += len(v)
    if not P: return np.zeros((0, 3)), np.zeros((0, 3), int)
    return np.concatenate(P), np.concatenate(I)

class Quads:
    """Accumulates vertical / arbitrary quads and triangles with attributes."""
    def __init__(self): self.p, self.n, self.uv, self.u2, self.c, self.i, self.k = [], [], [], [], [], [], 0
    def quad(self, a, b, c, d, nrm, uv, u2=(0, 0), col=(0, 0, 0, 0)):
        """a,b,c,d clockwise seen from the front"""
        self.p += [a, b, c, d]; self.n += [nrm]*4; self.uv += list(uv); self.u2 += [u2]*4; self.c += [col]*4
        k = self.k; self.i += [k, k+1, k+2, k, k+2, k+3]; self.k += 4
    def tri(self, a, b, c, nrm, uv, u2=(0, 0), col=(0, 0, 0, 0)):
        self.p += [a, b, c]; self.n += [nrm]*3; self.uv += list(uv); self.u2 += [u2]*3; self.c += [col]*3
        k = self.k; self.i += [k, k+1, k+2]; self.k += 3
    def poly(self, v, t, y, col=(0, 0, 0, 0)):
        self.p += [(x, y, z) for x, z in v]; self.n += [(0, 1, 0)]*len(v); self.uv += [(x, z) for x, z in v]; self.u2 += [(0, 0)]*len(v); self.c += [col]*len(v)
        self.i += list((t + self.k).ravel()); self.k += len(v)
    def arrays(self):
        return (np.array(self.p, float).reshape(-1, 3), np.array(self.n, float).reshape(-1, 3), np.array(self.i, int).reshape(-1, 3),
                np.array(self.uv, float).reshape(-1, 2), np.array(self.u2, float).reshape(-1, 2), np.array(self.c, float).reshape(-1, 4))
    def soup(self):
        p, _, i, *_ = self.arrays(); return p[i.ravel()] if len(i) else np.zeros((0, 3))
