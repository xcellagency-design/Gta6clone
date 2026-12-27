"""Street furniture and trees, original procedural meshes -> assets/props/*.glb (needs bpy)."""
import math, sys
from pathlib import Path
import numpy as np
sys.path.insert(0, str(Path(__file__).parent)); import bpy, build_vehicles as V
from build_vehicles import lathe, box_part, obj, export
OUT = Path("assets/props"); OUT.mkdir(parents=True, exist_ok=True)
V.MATS.clear(); V.MATS.update({"galv": (.38, .39, .40, 1), "wood": (.13, .10, .075, 1), "lamp": (1, .8, .55, 1), "black": (.02, .02, .02, 1), "yellow": (.55, .38, .04, 1), "red_l": (.9, .05, .03, 1), "amber_l": (.9, .5, .03, 1), "green_l": (.03, .8, .3, 1), "sign_red": (.45, .02, .02, 1), "white": (.8, .8, .78, 1), "hydrant": (.42, .03, .02, 1), "mail": (.02, .06, .22, 1), "glass": (.1, .12, .13, 1), "bark": (.10, .075, .055, 1), "leaf": (.10, .16, .05, 1), "bench": (.16, .11, .07, 1)})
def root(n): V.reset(); r = bpy.data.objects.new(n, None); bpy.context.collection.objects.link(r); return r
def tube(name, pts, rad, mat, r, n=8):
    P = np.array(pts, float); R = np.broadcast_to(rad, (len(P),)); v, f = [], []
    for i, p in enumerate(P):
        t = P[min(i+1, len(P)-1)]-P[max(i-1, 0)]; t /= np.linalg.norm(t); a = np.cross(t, (0, 0, 1) if abs(t[2]) < .9 else (1, 0, 0)); a /= np.linalg.norm(a); b = np.cross(t, a)
        v += [tuple(p + R[i]*(a*math.cos(q)+b*math.sin(q))) for q in np.linspace(0, 2*math.pi, n, endpoint=False)]
    for i in range(len(P)-1):
        for j in range(n): f.append((i*n+j, i*n+(j+1) % n, (i+1)*n+(j+1) % n, (i+1)*n+j))
    f.append(tuple(range(n))[::-1]); f.append(tuple((len(P)-1)*n+j for j in range(n)))
    o = obj(name, v, f, mat, r, 50); import bmesh; bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(o.data); bm.free(); return o
def finish(r, n): bpy.context.view_layer.update(); V.merged(r, n); export(r, OUT/f"{n}.glb")
# lamp: arm reaches +z, head at (0, 8.6, 2.6)
r = root("lamp"); tube("p", [(0, 0, 0), (0, 4, 0), (0, 8.2, 0)], [.10, .08, .06], "galv", r); tube("a", [(0, 8.0, 0), (0, 8.5, .5), (0, 8.72, 1.4), (0, 8.70, 2.3)], .035, "galv", r, 6); box_part("h", (0, 8.68, 2.55), (.24, .09, .62), "galv", r, .03); box_part("l", (0, 8.62, 2.6), (.17, .03, .40), "lamp", r, 0); lathe([(0, .16), (.25, .13), (.25, .001)], 8, "galv", "b", r).rotation_euler = (0, math.radians(-90), 0); finish(r, "lamp")
for nm, lit in (("pole", False), ("pole_lamp", True)):
    r = root(nm); tube("p", [(0, 0, 0), (0, 5, 0), (0, 10.2, 0)], [.16, .14, .11], "wood", r); box_part("x", (0, 9.35, 0), (2.1, .11, .09), "wood", r, 0)
    for x in (-.9, 0, .9): box_part("i", (x, 9.47, 0), (.06, .13, .06), "galv", r, 0)
    if lit: tube("a", [(0, 7.6, .1), (0, 8.1, .8), (0, 8.25, 1.9)], .03, "galv", r, 6); box_part("h", (0, 8.24, 2.15), (.24, .09, .56), "galv", r, .03); box_part("l", (0, 8.18, 2.2), (.17, .03, .36), "lamp", r, 0)
    else: lathe([(-.42, .001), (-.42, .2), (.42, .2), (.42, .001)], 10, "galv", "t", r).rotation_euler = (0, math.radians(90), 0); o = [c for c in r.children if c.name.startswith("t")][0]; o.location = (0, -.34, 8.3)
    finish(r, nm)
# signal: stands right of the lane, travel direction +z, faces oncoming drivers (-z); arm toward +x (left, over the lane)
r = root("signal"); tube("p", [(0, 0, 0), (0, 6.4, 0)], [.11, .09], "galv", r); tube("a", [(0, 6.1, 0), (2.5, 6.45, 0), (5.2, 6.55, 0)], [.06, .05, .04], "galv", r, 6)
for x, y in ((4.9, 5.75), (0.0, 3.3)):
    z = -.12 if x else -.22; box_part("b", (x, y, z), (.32, .98, .22), "yellow", r, .02)
    for k, m in enumerate(("red_l", "amber_l", "green_l")): o = lathe([(0, .001), (0, .115)], 14, m, m, r); o.rotation_euler = (0, 0, math.radians(90)); o.location = (x, -(z-.125), y+.30-.30*k); box_part("v", (x, y+.42-.30*k, z-.19), (.25, .02, .16), "black", r, 0)
finish(r, "signal")
r = root("stop"); tube("p", [(0, 0, 0), (0, 2.75, 0)], .028, "galv", r, 6)
for rad, z, m in ((.38, -.035, "white"), (.35, -.040, "sign_red")): a = [math.pi/8+i*math.pi/4 for i in range(8)]; obj("s", [(rad*math.cos(t), 2.45+rad*math.sin(t), z) for t in a], [tuple(range(8))[::-1]], m, r)
box_part("t", (0, 2.45, -.043), (.46, .15, .002), "white", r, 0); finish(r, "stop")
r = root("hydrant"); o = lathe([(0, .16), (.05, .16), (.06, .11), (.50, .11), (.52, .14), (.58, .13), (.68, .07), (.72, .03), (.72, .001)], 12, "hydrant", "b", r); o.rotation_euler = (0, math.radians(-90), 0); box_part("c", (0, .42, 0), (.36, .10, .10), "hydrant", r, .02); finish(r, "hydrant")
r = root("mailbox"); box_part("b", (0, .68, 0), (.52, .86, .50), "mail", r, .06)
for x in (-.2, .2):
    for z in (-.18, .18): box_part("l", (x, .13, z), (.05, .26, .05), "mail", r, 0)
finish(r, "mailbox")
r = root("bench"); [box_part("s", (0, .45, -.18+i*.12), (1.7, .04, .10), "bench", r, 0) for i in range(4)]; [box_part("k", (0, .62+i*.14, -.26-i*.03), (1.7, .10, .03), "bench", r, 0) for i in range(3)]; [box_part("g", (x, .24, 0), (.06, .46, .44), "black", r, 0) for x in (-.7, .7)]; finish(r, "bench")
r = root("bus_stop"); [box_part("p", (x, 1.25, z), (.07, 2.5, .07), "galv", r, 0) for x in (-1.9, 1.9) for z in (-.65, .65)]; box_part("r", (0, 2.55, 0), (4.1, .10, 1.6), "galv", r, .02); box_part("g", (0, 1.3, -.65), (3.7, 1.9, .02), "glass", r, 0); box_part("b", (0, .48, -.35), (2.4, .05, .36), "bench", r, 0); box_part("l", (0, 2.48, 0), (3.4, .02, .12), "lamp", r, 0); finish(r, "bus_stop")
# trees: crossed leaf cards with outward normals, uv into assets/textures/leaves.png
rg = np.random.default_rng(21)
for k, (h, rx, ry, cards) in enumerate(((8.5, 2.9, 2.8, 120), (11, 3.7, 3.8, 160), (7, 2.4, 2.5, 100), (9.5, 1.9, 3.9, 120))):
    r = root(f"tree{k}"); cy = h-ry*.95; tube("t", [(0, -.2, 0), (.05, h*.25, .03), (-.05, h*.55, 0), (0, cy+ry*.4, 0)], [.17+.02*k, .13, .09, .03], "bark", r, 7)
    for i in range(6): a = i*1.05+k; s = cy-ry*.5+.25*i; tube("br", [(0, s, 0), (math.cos(a)*rx*.45, s+.9, math.sin(a)*rx*.45), (math.cos(a)*rx*.75, s+1.6, math.sin(a)*rx*.75)], [.05, .035, .012], "bark", r, 4)
    V.merged(r, "trunk"); v, f, uv, nr = [], [], [], []
    clumps = [(np.array([0, cy, 0]), .62)]+[(np.array([math.cos(a)*rx*.52, cy+(rg.random()-.5)*ry*1.15, math.sin(a)*rx*.52]), .36+.16*rg.random()) for a in np.linspace(0, 6.28, 7, endpoint=False)+rg.random()]
    for i in range(cards):
        cc, cr = clumps[i % len(clumps)]; d = rg.normal(size=3); d /= np.linalg.norm(d); q = .45+.55*rg.random()**.5; c = cc+np.array([d[0]*rx*q, d[1]*ry*q, d[2]*rx*q])*cr; s = .62+.42*rg.random(); e = rg.normal(size=3); e /= np.linalg.norm(e); a = np.cross(d, e); a /= np.linalg.norm(a); b = np.cross(d+.5*e, a); b /= np.linalg.norm(b); j = len(v); v += [tuple(c+s*(-a-b)), tuple(c+s*(a-b)), tuple(c+s*(a+b)), tuple(c+s*(-a+b))]; f.append((j, j+1, j+2, j+3))
        o_ = (i % 2)*.5; uv += [(o_, 0), (o_+.5, 0), (o_+.5, 1), (o_, 1)]
        for x in range(4): n = np.array(v[j+x])-(0, cy-ry*.4, 0); n /= np.linalg.norm(n); nr.append((n[0], -n[2], n[1]))
    me = bpy.data.meshes.new("leaf"); me.from_pydata([(x, -z, y) for x, y, z in v], [], f); me.materials.append(bpy.data.materials["leaf"]); u = me.uv_layers.new(); [setattr(u.data[i], "uv", uv[i]) for i in range(len(uv))]; me.polygons.foreach_set("use_smooth", [True]*len(f)); me.normals_split_custom_set_from_vertices(nr); o = bpy.data.objects.new("leaf", me); bpy.context.collection.objects.link(o); o.parent = r; export(r, OUT/f"tree{k}.glb")
