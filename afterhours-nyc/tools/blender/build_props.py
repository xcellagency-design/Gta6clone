"""Street furniture and trees, original procedural meshes -> assets/props/*.glb (needs bpy)."""
import math, sys
from pathlib import Path
import numpy as np
sys.path.insert(0, str(Path(__file__).parent)); import bpy, build_vehicles as V
from build_vehicles import lathe, box_part, obj, export
OUT = Path("assets/props"); OUT.mkdir(parents=True, exist_ok=True)
V.MATS.clear(); V.MATS.update({"galv": (.38, .39, .40, 1), "wood": (.13, .10, .075, 1), "lamp": (1, .8, .55, 1), "black": (.02, .02, .02, 1), "yellow": (.55, .38, .04, 1), "red_l": (.9, .05, .03, 1), "amber_l": (.9, .5, .03, 1), "green_l": (.03, .8, .3, 1), "sign_red": (.45, .02, .02, 1), "white": (.8, .8, .78, 1), "hydrant": (.42, .03, .02, 1), "mail": (.02, .06, .22, 1), "glass": (.1, .12, .13, 1), "bark": (.10, .075, .055, 1), "leaf": (.10, .16, .05, 1), "bench": (.16, .11, .07, 1)})
V.MATS.update({"concrete": (.3, .29, .27, 1), "brick": (.17, .085, .06, 1), "painted": (.62, .61, .58, 1), "iron": (.06, .055, .05, 1), "cloth": (.5, .5, .5, 1), "plastic": (.5, .5, .5, 1), "unit": (.45, .45, .43, 1), "roof_shingle": (.09, .085, .08, 1), "gutter": (.66, .66, .64, 1), "clay": (.30, .12, .06, 1)})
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
for k, (h, rx, ry, cards) in enumerate(((8.5, 2.9, 2.8, 260), (11, 3.7, 3.8, 340), (7, 2.4, 2.5, 220), (9.5, 1.9, 3.9, 270))):
    r = root(f"tree{k}"); cy = h-ry*.95; tube("t", [(0, -.2, 0), (.05, h*.25, .03), (-.05, h*.55, 0), (0, cy+ry*.4, 0)], [.17+.02*k, .13, .09, .03], "bark", r, 7)
    for i in range(6): a = i*1.05+k; s = cy-ry*.5+.25*i; tube("br", [(0, s, 0), (math.cos(a)*rx*.45, s+.9, math.sin(a)*rx*.45), (math.cos(a)*rx*.75, s+1.6, math.sin(a)*rx*.75)], [.05, .035, .012], "bark", r, 4)
    V.merged(r, "trunk"); v, f, uv, nr = [], [], [], []
    clumps = [(np.array([0, cy, 0]), .62)]+[(np.array([math.cos(a)*rx*.52, cy+(rg.random()-.5)*ry*1.15, math.sin(a)*rx*.52]), .36+.16*rg.random()) for a in np.linspace(0, 6.28, 7, endpoint=False)+rg.random()]
    for i in range(cards):
        cc, cr = clumps[i % len(clumps)]; d = rg.normal(size=3); d /= np.linalg.norm(d); q = .45+.55*rg.random()**.5; c = cc+np.array([d[0]*rx*q, d[1]*ry*q, d[2]*rx*q])*cr; s = .46+.34*rg.random(); e = rg.normal(size=3); e /= np.linalg.norm(e); a = np.cross(d, e); a /= np.linalg.norm(a); b = np.cross(d+.5*e, a); b /= np.linalg.norm(b); j = len(v); v += [tuple(c+s*(-a-b)), tuple(c+s*(a-b)), tuple(c+s*(a+b)), tuple(c+s*(-a+b))]; f.append((j, j+1, j+2, j+3))
        o_ = (i % 2)*.5; uv += [(o_, 0), (o_+.5, 0), (o_+.5, 1), (o_, 1)]
        for x in range(4): n = np.array(v[j+x])-(0, cy-ry*.4, 0); n /= np.linalg.norm(n); nr.append((n[0], -n[2], n[1]))
    me = bpy.data.meshes.new("leaf"); me.from_pydata([(x, -z, y) for x, y, z in v], [], f); me.materials.append(bpy.data.materials["leaf"]); u = me.uv_layers.new(); [setattr(u.data[i], "uv", uv[i]) for i in range(len(uv))]; me.polygons.foreach_set("use_smooth", [True]*len(f)); me.normals_split_custom_set_from_vertices(nr); o = bpy.data.objects.new("leaf", me); bpy.context.collection.objects.link(o); o.parent = r; export(r, OUT/f"tree{k}.glb")

# ---- building kit (tools/world_builder/kit.py): +z points away from the wall
def bx(r, *a, b=.0): return box_part("b", a[:3], a[3:6], a[6], r, b)
for v in (0, 1):
    r = root(f"stoop{v}"); bx(r, 0, -.12, .58, 1.75, .54, 1.16, "concrete", b=.012); bx(r, 0, -.24, 1.32, 1.75, .44, .34, "concrete", b=.012); bx(r, 0, .158, .40, .80, .012, .46, "black")
    if v:
        for x in (-.80, .80):
            tube("rail", [(x, 1.02, .05), (x, 1.02, 1.05), (x, .86, 1.12)], .021, "black", r, 6)
            for z in (.06, .30, .55, .80, 1.05): tube("bal", [(x, .14, z), (x, 1.01, z)], .013 if 0 < z < 1 and z not in (.06,) else .02, "black", r, 5)
    finish(r, f"stoop{v}")
r = root("porch")
for x in (-.92, .92): bx(r, x, 1.27, 1.02, .11, 2.30, .11, "painted", b=.01); bx(r, x, .19, 1.02, .16, .14, .16, "painted"); bx(r, x, 2.40, 1.02, .16, .08, .16, "painted")
bx(r, 0, 2.50, .54, 2.10, .15, 1.16, "painted", b=.01)
for sd in (1, -1): o = obj("rf", [(sd*1.20, 2.55, -.02), (sd*1.20, 2.55, 1.26), (0, 3.05, 1.26), (0, 3.05, -.02)], [(0, 1, 2, 3) if sd < 0 else (3, 2, 1, 0)], "roof_shingle", r); obj("rf", [(sd*1.20, 2.51, 1.26), (sd*1.20, 2.56, 1.26), (0, 3.06, 1.26), (0, 2.99, 1.26)], [(0, 1, 2, 3) if sd > 0 else (3, 2, 1, 0)], "painted", r)
obj("gable", [(-1.08, 2.56, 1.13), (1.08, 2.56, 1.13), (0, 3.02, 1.13)], [(0, 1, 2)], "painted", r); finish(r, "porch")
r = root("chimney"); bx(r, 0, 1.25, 0, .62, 2.5, .50, "brick"); bx(r, 0, 2.38, 0, .70, .10, .58, "brick"); bx(r, 0, 2.53, 0, .76, .07, .64, "concrete", b=.015); tube("pot", [(0, 2.55, 0), (0, 2.86, 0)], .11, "clay", r, 10); tube("in", [(0, 2.861, 0), (0, 2.863, 0)], .085, "black", r, 10); obj("flash", [(-.36, 1.02, -.30), (.36, 1.02, -.30), (.36, 1.02, .30), (-.36, 1.02, .30)], [(0, 1, 2, 3)], "galv", r); finish(r, "chimney")
r = root("pipe"); bx(r, 0, .5, .045, .075, 1.0, .055, "gutter"); [bx(r, 0, y, .03, .12, .012, .065, "gutter") for y in (.22, .78)]; finish(r, "pipe")
r = root("gutter"); pr = [(-.01, 0), (0, -.085), (.035, -.115), (.085, -.105), (.115, -.05), (.125, .0), (.115, .0), (.075, -.09), (.01, -.08)]
obj("g", [(x, y, z) for x in (-.5, .5) for z, y in pr], [(i, i+1, i+1+len(pr), i+len(pr)) for i in range(len(pr)-1)]+[tuple(range(len(pr))), tuple(range(len(pr), 2*len(pr)))[::-1]], "gutter", r); o = r.children[-1]; import bmesh; bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(o.data); bm.free(); finish(r, "gutter")
r = root("hvac"); bx(r, 0, .11, 0, 2.3, .26, 1.5, "galv"); bx(r, 0, .82, 0, 2.2, 1.20, 1.4, "unit", b=.03)
for sd in (1, -1): bx(r, -.45, .82, sd*.702, 1.05, .92, .01, "black"); [bx(r, -.45, .42+i*.095, sd*.715, 1.05, .035, .035, "galv") for i in range(9)]; bx(r, .62, .86, sd*.706, .72, .86, .02, "galv", b=.005); bx(r, .90, .86, sd*.722, .03, .12, .02, "black")
for x in (-.5, .5): o = lathe([(0, .40), (.10, .40), (.10, .36), (.02, .35), (.02, .001)], 20, "black", "fan", r); o.rotation_euler = (0, math.radians(-90), 0); o.location = (x, 0, 1.42); [tube("w", [(x-.38, 1.525, z), (x+.38, 1.525, z)], .006, "galv", r, 3) for z in (-.24, -.12, 0, .12, .24)]
bx(r, 1.45, .40, 0, .75, .42, .60, "galv", b=.01); bx(r, 1.72, .16, 0, .42, .36, .60, "galv", b=.01); tube("gas", [(-1.1, .5, .4), (-1.4, .5, .4), (-1.4, .06, .4), (-3.4, .06, .4)], .025, "yellow", r, 5); finish(r, "hvac")
r = root("vent"); tube("s", [(0, -.05, 0), (0, .55, 0)], .10, "galv", r, 10); lathe([(.50, .20), (.56, .20), (.68, .05), (.69, .001)], 12, "galv", "cap", r).rotation_euler = (0, math.radians(-90), 0); finish(r, "vent")
r = root("cond"); bx(r, 0, .04, 0, .95, .10, .95, "concrete", b=.01); bx(r, 0, .50, 0, .74, .80, .74, "black"); [bx(r, x, .50, z, .06, .84, .06, "unit") for x in (-.38, .38) for z in (-.38, .38)]; bx(r, 0, .92, 0, .84, .05, .84, "unit", b=.015)
for i in range(11): y = .15+i*.072; [bx(r, *q, "unit") for q in ((0, y, .385, .74, .018, .02), (0, y, -.385, .74, .018, .02), (.385, y, 0, .02, .018, .74), (-.385, y, 0, .02, .018, .74))]
o = lathe([(0, .30), (.02, .30), (.021, .28), (.005, .27), (.005, .001)], 18, "black", "fan", r); o.rotation_euler = (0, math.radians(-90), 0); o.location = (0, 0, .94); finish(r, "cond")
r = root("meter"); bx(r, 0, 0, .07, .24, .36, .13, "unit", b=.012); o = lathe([(0, .085), (.06, .085), (.085, .06), (.09, .001)], 14, "glass", "gl", r); o.rotation_euler = (0, 0, math.radians(-90)); o.location = (0, -.13, .04); tube("c", [(0, .15, .05), (0, 1.9, .05)], .022, "galv", r, 6); tube("c", [(0, -.15, .05), (0, -1.45, .05)], .018, "galv", r, 6); finish(r, "meter")
r = root("bin"); w0, w1 = .235, .29; q = [(sx*w, y, sz*w*1.12+z) for y, w, z in ((.08, w0, 0), (.98, w1, .02)) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]; o = obj("b", q, [(0, 1, 2, 3), (4, 7, 6, 5)]+[(i, 4+i, 4+(i+1) % 4, (i+1) % 4) for i in range(4)], "plastic", r); bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bmesh.ops.bevel(bm, geom=bm.edges[:], offset=.03, segments=2, affect="EDGES"); bm.to_mesh(o.data); bm.free()
bx(r, 0, 1.03, .03, .64, .07, .74, "plastic", b=.028); tube("h", [(-.24, .99, -.36), (.24, .99, -.36)], .017, "black", r, 6)
for x in (-.25, .25): tube("w", [(x-.03, .11, -.24), (x+.03, .11, -.24)], .11, "black", r, 12)
finish(r, "bin")
r = root("fence0"); [bx(r, x, .88, 0, .12, 1.84, .12, "painted", b=.01) for x in (-1.0,)]; bx(r, -1.0, 1.83, 0, .16, .05, .16, "painted", b=.015); bx(r, 0, .16, 0, 1.92, .16, .05, "painted"); bx(r, 0, 1.68, 0, 1.92, .12, .05, "painted"); [bx(r, -.86+i*.156, .93, 0, .148, 1.42, .024, "painted") for i in range(12)]; finish(r, "fence0")
r = root("fence1"); [bx(r, x, .88, -.05, .10, 1.80, .10, "wood") for x in (-1.0,)]; [bx(r, 0, y, -.03, 2.0, .09, .045, "wood") for y in (.35, 1.45)]; [bx(r, -.92+i*.153, .88+.02*math.sin(i*2.3), .012, .138, 1.72, .02, "wood") for i in range(13)]; finish(r, "fence1")
r = root("awning"); f = [(-.5, 0, 0), (.5, 0, 0), (.5, -.44, 1.05), (-.5, -.44, 1.05), (-.5, -.66, 1.06), (.5, -.66, 1.06), (-.5, -.44, 0), (.5, -.44, 0)]
obj("a", f, [(0, 3, 2, 1), (3, 4, 5, 2), (0, 6, 3), (1, 2, 7)], "cloth", r); [obj("a2", [(x, y-.01, z) for x, y, z in f], [(1, 2, 3, 0), (2, 5, 4, 3)], "cloth", r)]; tube("fr", [(-.5, -.45, 1.03), (.5, -.45, 1.03)], .012, "galv", r, 5); finish(r, "awning")
r = root("manhole"); o = lathe([(-.02, .34), (.010, .335), (.010, .31), (.004, .305), (.004, .29), (.009, .285), (.009, .001)], 28, "iron", "m", r); o.rotation_euler = (0, math.radians(-90), 0)
for i in range(-4, 5):
    for j in range(-4, 5):
        if math.hypot(i, j) < 4.4: bx(r, i*.058, .011, j*.058, .034, .008, .034, "iron")
finish(r, "manhole")
r = root("drain"); bx(r, 0, .002, 0, .50, .012, .92, "iron"); bx(r, 0, .009, 0, .40, .002, .82, "black"); [bx(r, 0, .010, -.36+i*.09, .40, .010, .030, "iron") for i in range(9)]; finish(r, "drain")
r = root("litterbin"); lathe([(.05, .001), (.05, .23), (.86, .27), (.88, .29), (.92, .29), (.95, .20), (.93, .19), (.80, .18), (.80, .001)], 20, "black", "b", r).rotation_euler = (0, math.radians(-90), 0); [bx(r, .275*math.cos(a), .47, .275*math.sin(a), .03, .76, .03, "iron") for a in np.linspace(0, 6.283, 14, endpoint=False)]; finish(r, "litterbin")
r = root("shrub"); v, f, uv, nr = [], [], [], []; tube("st", [(0, -.05, 0), (0, .35, 0)], .03, "bark", r, 4)
for i in range(110):
    d = rg.normal(size=3); d /= np.linalg.norm(d); d[1] = abs(d[1])*.95-.12; c = np.array([d[0]*.50, .46+d[1]*.42, d[2]*.50])*(.72+.28*rg.random()); s = .13+.08*rg.random(); e = rg.normal(size=3); a = np.cross(d, e); a /= np.linalg.norm(a); b = np.cross(d, a)+d*.5; j = len(v); v += [tuple(c+(-a-b)*s), tuple(c+(a-b)*s), tuple(c+(a+b)*s), tuple(c+(-a+b)*s)]; f.append((j, j+1, j+2, j+3)); o_ = (i % 2)*.5; uv += [(o_, 0), (o_+.5, 0), (o_+.5, 1), (o_, 1)]
    for x in range(4): n = np.array(v[j+x])-(0, .1, 0); n /= np.linalg.norm(n); nr.append((n[0], -n[2], n[1]))
me = bpy.data.meshes.new("leaf"); me.from_pydata([(x, -z, y) for x, y, z in v], [], f); me.materials.append(bpy.data.materials["leaf"]); u = me.uv_layers.new(); [setattr(u.data[i], "uv", uv[i]) for i in range(len(uv))]; me.polygons.foreach_set("use_smooth", [True]*len(f)); me.normals_split_custom_set(nr); o = bpy.data.objects.new("leaf", me); bpy.context.collection.objects.link(o); o.parent = r; export(r, OUT/"shrub.glb")
