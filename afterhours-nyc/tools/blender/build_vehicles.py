"""Original vehicle meshes, generated in Blender (bpy) and exported to GLB.

  python tools/blender/build_vehicles.py          (needs `pip install bpy`, Python 3.13)

Design frame: x left(+)/right(-), y up, z forward; metres; origin on the ground midway
between the axles. Converted to Blender's Z-up on creation, so the GLB arrives in Godot
with +Z forward, matching the wheel hardpoints in data/vehicles/*.json.
No real vehicle was used as a reference mesh; proportions come from the parameters below.
"""
import math, sys
from pathlib import Path
import bpy, bmesh, numpy as np

OUT = Path("assets/vehicles")

def pchip(x, y):
    x, y = np.array(x, float), np.array(y, float); h = np.diff(x); d = np.diff(y)/h; m = np.zeros_like(y)
    for i in range(1, len(x)-1):
        if d[i-1]*d[i] > 0: w1, w2 = 2*h[i]+h[i-1], h[i]+2*h[i-1]; m[i] = (w1+w2)/(w1/d[i-1]+w2/d[i])
    m[0], m[-1] = d[0], d[-1]
    def f(q):
        q = np.clip(np.asarray(q, float), x[0], x[-1]); i = np.clip(np.searchsorted(x, q, side="right")-1, 0, len(h)-1); t = (q-x[i])/h[i]
        return (2*t**3-3*t**2+1)*y[i] + (t**3-2*t**2+t)*h[i]*m[i] + (-2*t**3+3*t**2)*y[i+1] + (t**3-t**2)*h[i]*m[i+1]
    return f

MATS = {"paint": (.45, .05, .04, 1), "glass": (.02, .025, .03, 1), "trim": (.02, .02, .022, 1), "chrome": (.6, .6, .62, 1), "headlight": (.8, .82, .85, 1), "taillight": (.35, .01, .01, 1),
        "reverse": (.6, .6, .6, 1), "indicator": (.7, .3, .03, 1), "tire": (.018, .018, .02, 1), "rim": (.42, .43, .45, 1), "disc": (.35, .34, .33, 1), "caliper": (.5, .04, .03, 1), "interior": (.035, .034, .036, 1), "plate": (.75, .74, .68, 1), "under": (.012, .012, .013, 1)}

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for n, c in MATS.items():
        m = bpy.data.materials.new(n); m.use_nodes = True; b = m.node_tree.nodes.get("Principled BSDF")
        if b: b.inputs["Base Color"].default_value = c; b.inputs["Roughness"].default_value = .4

def obj(name, verts, faces, mats, parent=None, smooth=40, loc=(0, 0, 0)):
    """faces: index lists; mats: one name or one per face"""
    me = bpy.data.meshes.new(name); v = np.asarray(verts, float); me.from_pydata([(x, -z, y) for x, y, z in v], [], [list(map(int, f)) for f in faces])
    names = [mats] if isinstance(mats, str) else list(dict.fromkeys(mats))
    for n in names: me.materials.append(bpy.data.materials[n])
    if not isinstance(mats, str):
        for p, n in zip(me.polygons, mats): p.material_index = names.index(n)
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); o.location = (loc[0], -loc[2], loc[1])
    if parent: o.parent = parent
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5); bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=bm.edges)
    for e in bm.edges: e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(0) < math.radians(smooth)
    for f in bm.faces: f.smooth = True
    bm.to_mesh(me); bm.free(); return o

def box_part(name, c, s, mat, parent=None, bevel=.012):
    x, y, z = np.array(s)/2; v = [(i*x+c[0], j*y+c[1], k*z+c[2]) for i in (-1, 1) for j in (-1, 1) for k in (-1, 1)]
    o = obj(name, v, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], mat, parent)
    bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel: bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(bevel, min(s)*.4), segments=2, affect="EDGES", profile=.6)
    bm.to_mesh(o.data); bm.free(); return o

def lathe(prof, n, mat, name, parent=None, a0=0, a1=2*math.pi, loc=(0, 0, 0)):
    """prof: (axial x, radius)"""
    full = abs(a1-a0-2*math.pi) < 1e-6; m = n if full else n+1; v = [(x, r*math.cos(a), r*math.sin(a)) for a in np.linspace(a0, a1, n, endpoint=not full) for x, r in prof] if full else [(x, r*math.cos(a), r*math.sin(a)) for a in np.linspace(a0, a1, m) for x, r in prof]
    k = len(prof); f = [(i*k+j, i*k+j+1, ((i+1) % m)*k+j+1, ((i+1) % m)*k+j) for i in range(n) for j in range(k-1)]
    return obj(name, v, f, mat, parent, loc=loc)

class Body:
    def __init__(s, P): s.P = P; s.z = P["z"]; s.f = {k: pchip(P["zs"], v) for k, v in P["curves"].items()}
    def lower(s, z, n):
        f = {k: float(v(z)) for k, v in s.f.items()}; hw, yb, ys, yt = f["hw"], f["bot"], f["belt"], f["top"]
        ys = min(ys, yt - .015); H = ys - yb
        pts = [(0, yb), (hw*.80, yb), (hw*.93, yb+.035*min(1, H/.3)), (hw*.965, yb+H*.24), (hw, yb+H*.52), (hw*.985, yb+H*.80), (hw*.955, yb+H*.95), (hw*.90, ys+.012), (hw*.62, yt-.022), (hw*.3, yt-.004), (0, yt)]
        u = np.array([0, .10, .16, .27, .42, .56, .63, .69, .82, .92, 1]); U = np.concatenate([np.linspace(0, .10, 3), np.linspace(.10, .69, n)[1:], np.linspace(.69, 1, max(4, n//2))[1:]])
        p = np.array(pts); return np.column_stack([pchip(u, p[:, 0])(U), pchip(u, p[:, 1])(U)]), U

def build_body(name, P, hi=True):
    B = Body(P); L0, L1 = P["zs"][0], P["zs"][-1]; nz, nu = (92, 20) if hi else (30, 9)
    keyz = [w for a in P["axles"] for w in (a-P["arch"], a, a+P["arch"])] + P.get("cuts", []); zz = np.unique(np.round(np.concatenate([np.linspace(L0, L1, nz), keyz if hi else P.get("cuts", [])]), 3)); zz = zz[np.concatenate([[True], np.diff(zz) > (.012 if hi else .05)])]
    S = [B.lower(z, nu)[0] for z in zz]; U = B.lower(0, nu)[1]; k = len(U); root = bpy.data.objects.new(name, None); bpy.context.collection.objects.link(root)
    V = np.array([(x, y, z) for z, s in zip(zz, S) for x, y in s]); F = []; M = []; part = []
    def inside(v): return any((v[2]-a)**2 + (v[1]-P["wheel_y"])**2 < P["arch"]**2 for a in P["axles"]) and v[0] > P["track"]/2-.24
    ins = np.array([inside(v) for v in V])
    for i in range(len(zz)-1):
        for j in range(k-1):
            q = [i*k+j, i*k+j+1, (i+1)*k+j+1, (i+1)*k+j]
            if ins[q].all(): continue
            F.append(q)
    for i in np.where(ins)[0]:  # snap leftover interior verts to the arch circle
        a = min(P["axles"], key=lambda t: abs(t-V[i, 2])); d = np.array([V[i, 1]-P["wheel_y"], V[i, 2]-a]); r = np.hypot(*d); d = d/r if r > 1e-6 else np.array([1, 0]); V[i, 1], V[i, 2] = P["wheel_y"]+d[0]*P["arch"], a+d[1]*P["arch"]
    pan = P["panels"]
    for q in F:
        c = V[q].mean(0); uu = U[[t % k for t in q]].mean(); pn, m = "body", "paint"
        if uu < .10: pn, m = "chassis", "under"
        elif uu < .16: m = "trim"
        for n_, fn in pan.items():
            if fn(c[0], c[1], c[2], uu): pn = n_
        for m_, fn in P["zones"]:
            if fn(c[0], c[1], c[2], uu): m = m_; break
        part.append(pn); M.append(m)
    # end caps
    for i, z in ((0, L0), (len(zz)-1, L1)):
        ring = list(range(i*k, i*k+k)); cen = len(V); V = np.vstack([V, [0, V[ring, 1].mean(), z]])
        for j in range(k-1):
            q = (ring[j], ring[j+1], cen); F.append(q if i == 0 else q[::-1]); c = V[list(q)].mean(0); part.append("front_bumper" if i else "rear_bumper"); M.append(next((m_ for m_, fn in P["zones"] if fn(c[0], c[1], c[2], .4)), "paint"))
    names = sorted(set(part)) if hi else ["body"]
    for n_ in names:
        idx = [i for i in range(len(F)) if not hi or part[i] == n_]; f2 = [F[i] for i in idx]; m2 = [M[i] for i in idx]
        nV = len(V); W = np.vstack([V, V*[-1, 1, 1]]); ff = f2 + [tuple(x+nV for x in reversed(q)) for q in f2]
        o = obj(n_ if hi else name+"_body", W, ff, m2+m2, root)
        bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        if hi and n_ not in ("chassis",):
            bmesh.ops.inset_region(bm, faces=bm.faces[:], thickness=.006, depth=0, use_boundary=True, use_even_offset=True)
            be = [e for e in bm.edges if e.is_boundary]; r = bmesh.ops.extrude_edge_only(bm, edges=be); nv = [g for g in r["geom"] if isinstance(g, bmesh.types.BMVert)]
            for v in nv: 
                n = sum((f.normal for f in v.link_faces if len(f.verts)), v.normal*0); c = v.co.copy(); s_ = -1 if c.x > 0 else 1
                v.co.x += s_*.014 if abs(c.x) > .5 else 0; v.co.z -= .012 if abs(c.x) <= .75 else 0
        bm.to_mesh(o.data); bm.free()
    # wheel wells
    for a in P["axles"]:
        for sd in (1, -1):
            r = P["arch"]; an = np.linspace(-.25*math.pi, 1.25*math.pi, 15 if hi else 7); xs = (P["track"]/2+.085, P["track"]/2-.26); v = [(sd*x, P["wheel_y"]+r*math.sin(t), a+r*math.cos(t)) for t in an for x in xs]; f = [(2*i, 2*i+1, 2*i+3, 2*i+2) for i in range(len(an)-1)]
            cen = len(v); v.append((sd*xs[1], P["wheel_y"], a)); f += [(2*i+1, cen, 2*i+3) for i in range(len(an)-1)]
            f = f if sd < 0 else [q[::-1] for q in f]; obj("well", v, f, "under", root)
    greenhouse(name, P, root, hi, B); return root

def greenhouse(name, P, root, hi, B):
    G = P["cabin"]; zs = G["z"]; top = pchip(zs, G["top"]); hb = pchip(zs, G["hw_base"]); ht = pchip(zs, G["hw_top"]); n = 40 if hi else 12; zz = np.unique(np.round(np.concatenate([np.linspace(zs[0], zs[-1], n), G["cuts"]]), 3)); zz = zz[np.concatenate([[True], np.diff(zz) > .012])]; nu = 9 if hi else 4; nr = 7 if hi else 3; V, F, M = [], [], []; k = nu+nr
    for z in zz:
        yb = float(B.f["belt"](z))-.02; yb = min(yb, float(B.f["top"](z))-.03); yt = float(top(z)); b, t = float(hb(z)), float(ht(z)); H = max(.004, yt-yb); t = b + (t-b)*min(1, H/G["h"])
        for j in range(nu): u = j/(nu-1); V.append((b+(t-b)*u**1.15, yb+(H*.90)*u, z))
        for j in range(1, nr+1): u = j/nr; a = u*math.pi/2; V.append((t*(1-u)**.86 if u < 1 else 0, yb+H*(.90+.10*math.sin(a)), z))
    for i in range(len(zz)-1):
        zc = (zz[i]+zz[i+1])/2
        for j in range(k-1):
            u = (j+.5)/(nu-1) if j < nu-1 else 1+(j-nu+1.5)/nr; F.append((i*k+j, i*k+j+1, (i+1)*k+j+1, (i+1)*k+j)); m = "paint"
            if j < nu-1:
                m = "trim" if u < .10 else "glass" if any(a < zc < b for a, b in G["side_glass"]) and u < .93 and float(top(zc)) > G["min_side"] else ("trim" if any(a < zc < b for a, b in G.get("pillar", [])) else "paint")
            elif any(a < zc < b for a, b in G["top_glass"]) and u > 1.08: m = "glass"
            M.append(m)
    nV = len(V); W = V + [(-x, y, z) for x, y, z in V]; FF = F + [tuple(x+nV for x in reversed(q)) for q in F]; MM = M+M
    if not hi: obj(name+"_cabin", W, FF, MM, root); return
    for nm, sel in (("roof", lambda m: m != "glass"), ("glass", lambda m: m == "glass")): i = [q for q, m in enumerate(MM) if sel(m)]; obj(nm, W, [FF[q] for q in i], [MM[q] for q in i], root, smooth=35)

def wheel(name, R, W, rim_r, spokes, hi=True, style="split"):
    root = bpy.data.objects.new(name, None); bpy.context.collection.objects.link(root); n = 48 if hi else 14; w = W/2; s = R-rim_r
    tp = [(-w*.80, rim_r-.004), (-w*.98, rim_r+s*.35), (-w, rim_r+s*.6), (-w*.92, R-.012), (-w*.78, R-.002)]; groove = [(-w*.40, R), (-w*.39, R-.007), (-w*.33, R-.007), (-w*.32, R)] if hi else []; mid = groove + [(-a, r) for a, r in groove[::-1]]; tp = tp + mid + [(-a, r) for a, r in tp[::-1]]
    lathe(tp, n, "tire", "tire", root)
    barrel = [(w*.80, rim_r), (w*.86, rim_r+.008), (w*.84, rim_r-.012), (w*.60, rim_r-.03), (-w*.7, rim_r-.035), (-w*.80, rim_r)]; lathe(barrel, n, "rim", "barrel", root)
    if not hi: lathe([(w*.55, 0.001), (w*.6, rim_r*.3), (w*.5, rim_r-.03)], n, "rim", "face", root); return root
    V, F = [], []
    def spoke(a, wd0, wd1, x0, x1):
        r0, r1 = .045, rim_r-.018; k = len(V); ca, sa = math.cos(a), math.sin(a)
        for r, wd, x, th in ((r0, wd0, x0, .03), ((r0+r1)*.55, (wd0+wd1)*.42, (x0+x1)/2+.012, .024), (r1, wd1, x1, .03)):
            for s_, dx in ((-1, 0), (-.62, .009), (.62, .009), (1, 0), (1, -th), (-1, -th)): t = s_*wd/2; V.append((x+dx, r*ca-t*sa, r*sa+t*ca))
        for q in range(2):
            for j in range(6): a_, b_ = k+q*6+j, k+q*6+(j+1) % 6; F.append((a_, b_, b_+6, a_+6))
    for i in range(spokes):
        a = 2*math.pi*i/spokes
        if style == "split":
            for o in (-.17, .17): spoke(a+o, .030, .026, w*.42, w*.70)
        elif style == "mesh":
            for o in (-.28, .28): spoke(a+o, .020, .018, w*.45, w*.72)
        else: spoke(a, .062, .046, w*.36, w*.70)
    o = obj("spokes", V, F, "rim", root, smooth=30); bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(o.data); bm.free()
    lathe([(w*.52, .001), (w*.52, .026), (w*.44, .034), (w*.40, .062), (w*.20, .066)], 24, "rim", "hub", root)
    for i in range(5): a = 2*math.pi*(i+.5)/5; lathe([(w*.46, .001), (w*.46, .008), (w*.38, .009)], 6, "chrome", "nut", root, loc=(0, .047*math.cos(a), .047*math.sin(a)))
    return root

def export(root, path):
    bpy.ops.object.select_all(action="DESELECT"); todo = [root]
    while todo: o = todo.pop(); o.select_set(True); todo += list(o.children)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_yup=True, export_apply=True, export_animations=False)
    print("exported", path, path.stat().st_size, "bytes", sum(len(c.data.loop_triangles) or sum(len(p.vertices)-2 for p in c.data.polygons) for c in root.children_recursive if c.type == "MESH"), "tris")

# ------------------------------------------------------------------ Halloran Vesper: long-bonnet RWD coupe
VES = dict(z=0, axles=(1.30, -1.27), arch=.365, wheel_y=.325, track=1.52,
  zs=[-2.14, -2.08, -1.92, -1.60, -1.27, -.95, -.45, .10, .60, .95, 1.30, 1.65, 1.95, 2.14, 2.22],
  curves=dict(hw=[.66, .755, .84, .885, .905, .885, .862, .858, .868, .880, .892, .868, .800, .690, .575],
              bot=[.36, .27, .215, .19, .175, .165, .160, .160, .160, .165, .17, .175, .18, .20, .25],
              belt=[.70, .80, .845, .86, .865, .845, .815, .795, .780, .772, .762, .725, .655, .575, .50],
              top=[.74, .87, .915, .925, .93, .925, .92, .915, .905, .885, .860, .815, .735, .625, .53]),
  cuts=[.62, -.62, 1.93, .78, -1.62, -1.98],
  panels=dict(hood=lambda x, y, z, u: u > .70 and .78 < z < 1.93, trunk=lambda x, y, z, u: u > .70 and z < -1.62 and z > -2.1, door=lambda x, y, z, u: .16 < u < .69 and -.62 < z < .62,
              front_bumper=lambda x, y, z, u: z > 1.93 and u >= .10, rear_bumper=lambda x, y, z, u: z < -1.98 and u >= .10, sill=lambda x, y, z, u: .10 < u < .17 and -.9 < z < .93),
  zones=[("headlight", lambda x, y, z, u: z > 1.98 and .545 < u < .69 and x > .36), ("trim", lambda x, y, z, u: z > 2.03 and .20 < u < .46 and x < .60), ("indicator", lambda x, y, z, u: 1.93 < z < 2.06 and .47 < u < .52), ("taillight", lambda x, y, z, u: z < -2.03 and .52 < u < .67 and x > .22), ("trim", lambda x, y, z, u: z < -2.04 and .10 < u < .30)],
  cabin=dict(z=[-1.62, -1.40, -1.05, -.62, -.30, .02, .36, .70, .86], top=[.932, 1.03, 1.165, 1.262, 1.285, 1.275, 1.135, .965, .885], hw_base=[.60, .70, .775, .80, .802, .800, .79, .755, .70], hw_top=[.44, .50, .545, .575, .585, .58, .575, .56, .55], h=.46, min_side=1.03,
             cuts=[.62, -.50, -.56, -1.0], side_glass=[(-1.06, -.56), (-.50, .62)], pillar=[(-.56, -.50)], top_glass=[(.03, .82), (-1.55, -.72)]))
VES["zs"] = VES["zs"]

def vesper():
    reset(); r = build_body("vesper", VES)
    for sd in (1, -1):
        box_part("mirror", (sd*.925, .915, .50), (.17, .10, .085), "paint", r, .03); box_part("mirror_stalk", (sd*.845, .875, .50), (.10, .025, .045), "trim", r); box_part("mirror_glass", (sd*.925, .915, .455), (.135, .072, .006), "chrome", r, 0)
        box_part("handle", (sd*.868, .70, -.44), (.022, .022, .13), "trim", r, .008); box_part("reverse_light", (sd*.30, .43, -2.142), (.12, .035, .03), "reverse", r)
        lathe([(-.09, .036), (.0, .040), (.0, .034), (-.09, .030)], 20, "chrome", "exhaust_tip", r); o = bpy.context.collection.objects[-1]; o.rotation_euler = (0, 0, math.radians(-90)); o.location = (sd*.47, 2.14, .30)
        # seats
        box_part("seat_base", (sd*.36, .36, -.28), (.48, .16, .50), "interior", r, .05); box_part("seat_back", (sd*.36, .66, -.56), (.46, .58, .13), "interior", r, .05); box_part("headrest", (sd*.36, 1.0, -.60), (.24, .15, .08), "interior", r, .03)
    box_part("dash", (0, .78, .52), (1.42, .20, .34), "interior", r, .05); box_part("binnacle", (.36, .905, .42), (.32, .07, .16), "interior", r, .03); box_part("tunnel", (0, .40, -.05), (.22, .26, 1.0), "interior", r, .03); box_part("shifter", (0, .57, .08), (.03, .12, .03), "chrome", r, .01); box_part("bulkhead", (0, .60, -.92), (1.3, .56, .05), "interior", r); box_part("floor", (0, .22, -.15), (1.42, .04, 1.55), "interior", r, 0)
    for i in range(3): box_part("pedal", (.28+i*.09, .36, .56), (.05, .09, .02), "chrome", r, .006)
    box_part("plate_rear", (0, .56, -2.150), (.31, .155, .012), "plate", r, .003); box_part("splitter", (0, .185, 2.02), (1.28, .018, .30), "trim", r, .006); box_part("duck_lip", (0, .900, -2.035), (1.20, .035, .13), "paint", r, .014)
    box_part("diffuser", (0, .315, -2.10), (1.16, .15, .11), "trim", r, .02); box_part("light_panel", (0, .715, -2.138), (1.24, .135, .02), "trim", r, .008)
    for sd in (1, -1): box_part("tail_lamp", (sd*.44, .715, -2.146), (.30, .085, .02), "taillight", r, .01); box_part("tail_ind", (sd*.225, .715, -2.146), (.09, .085, .02), "indicator", r, .01)
    # steering wheel, own pivot
    piv = bpy.data.objects.new("steering_wheel", None); bpy.context.collection.objects.link(piv); piv.parent = r; piv.location = (.36, -.245, .835); piv.rotation_euler = (math.radians(-68), 0, 0)
    n, m = 28, 8; v = [((.175+.015*math.cos(b))*math.cos(a), .015*math.sin(b), (.175+.015*math.cos(b))*math.sin(a)) for a in np.linspace(0, 2*math.pi, n, endpoint=False) for b in np.linspace(0, 2*math.pi, m, endpoint=False)]
    obj("rim_ring", v, [(i*m+j, i*m+(j+1) % m, ((i+1) % n)*m+(j+1) % m, ((i+1) % n)*m+j) for i in range(n) for j in range(m)], "interior", piv); box_part("sw_spoke", (0, 0, 0), (.33, .018, .035), "interior", piv); box_part("sw_spoke2", (0, 0, -.08), (.035, .018, .16), "interior", piv); box_part("sw_hub", (0, 0, 0), (.09, .035, .08), "interior", piv)
    export(r, OUT/"vesper.glb")
    for nm, sp, st in (("wheel_split5", 5, "split"), ("wheel_mesh8", 8, "mesh"), ("wheel_solid6", 6, "solid")): reset(); export(wheel(nm, .325, .235, .232, sp, True, st), OUT/f"{nm}.glb")
    reset(); r = bpy.data.objects.new("brake", None); bpy.context.collection.objects.link(r); lathe([(.012, .07), (.012, .160), (-.012, .160), (-.012, .07)], 32, "disc", "disc", r); lathe([(-.045, .105), (-.045, .172), (.04, .172), (.04, .105), (-.045, .105)], 6, "caliper", "caliper", r, a0=-.45, a1=.45); export(r, OUT/"brake.glb")

def merged(root, name):
    ms = [o for o in root.children_recursive if o.type == "MESH"]; bpy.ops.object.select_all(action="DESELECT")
    for o in ms: o.select_set(True)
    bpy.context.view_layer.objects.active = ms[0]; bpy.ops.object.join(); ms[0].name = name; return root

def street(name, scale_h, L, W, bonnet, cabin, wheel_r, open_bed=False):
    """Low-poly parked/traffic body with wheels merged in (one mesh, few surfaces)."""
    reset(); h = L/2; ax = (h*.60, -h*.60); H = scale_h; bt = H*.56; hd = H*.60*bonnet
    P = dict(z=0, axles=ax, arch=wheel_r+.05, wheel_y=wheel_r, track=W-.24, zs=[-h, -h*.96, -h*.8, -h*.4, 0, h*.4, h*.8, h*.96, h],
      curves=dict(hw=[W*.40, W*.465, W*.495, W*.5, W*.5, W*.5, W*.49, W*.45, W*.37], bot=[.36, .27, .22, .2, .2, .2, .22, .25, .34], belt=[bt*.92, bt, bt*1.02, bt*1.01, bt, hd*.98, hd*.95, hd*.86, hd*.7], top=[bt*.96, bt*1.03, bt*1.06, bt*1.05, bt*1.04, hd*1.05, hd*1.0, hd*.92, hd*.76]),
      panels={}, zones=[("headlight", lambda x, y, z, u: z > h*.88 and .47 < u < .69 and x > W*.24), ("trim", lambda x, y, z, u: z > h*.9 and .15 < u < .42), ("taillight", lambda x, y, z, u: z < -h*.9 and .45 < u < .69 and x > W*.24)], cabin=cabin(h, H, W, bt))
    r = build_body(name, P, hi=False)
    for a in ax:
        for sd in (1, -1):
            w = wheel("w", wheel_r, .2, wheel_r*.68, 5, hi=False); w.parent = r; w.location = (sd*P["track"]/2, -a, wheel_r)
            if sd < 0: w.rotation_euler = (0, 0, math.pi)
    bpy.context.view_layer.update(); merged(r, name); export(r, OUT/f"{name}.glb")

if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True); vesper()
    sed = lambda h, H, W, b: dict(z=[-h*.82, -h*.52, -h*.3, h*.1, h*.42, h*.5], top=[b*1.05, H*.94, H, H*.99, b*1.12, b*1.03], hw_base=[W*.4, W*.45, W*.46, W*.46, W*.44, W*.42], hw_top=[W*.32, W*.34, W*.35, W*.35, W*.34, W*.34], h=H-b, min_side=b*1.2, cuts=[-h*.12], side_glass=[(-h*.6, -h*.14), (-h*.1, h*.34)], top_glass=[(h*.12, h*.48), (-h*.8, -h*.5)])
    suv = lambda h, H, W, b: dict(z=[-h*.95, -h*.88, -h*.6, h*.12, h*.44, h*.52], top=[b*1.06, H*.95, H, H*.985, b*1.12, b*1.03], hw_base=[W*.43, W*.455, W*.465, W*.465, W*.45, W*.42], hw_top=[W*.36, W*.375, W*.38, W*.38, W*.36, W*.36], h=H-b, min_side=b*1.15, cuts=[-h*.45, -h*.05], side_glass=[(-h*.84, -h*.47), (-h*.43, -h*.07), (-h*.03, h*.36)], top_glass=[(h*.14, h*.5), (-h*.94, -h*.86)])
    van = lambda h, H, W, b: dict(z=[-h*.985, -h*.96, 0, h*.30, h*.62, h*.70], top=[b*1.06, H*.98, H, H*.97, b*1.12, b*1.03], hw_base=[W*.47, W*.475, W*.475, W*.475, W*.45, W*.42], hw_top=[W*.42, W*.43, W*.43, W*.42, W*.38, W*.36], h=H-b, min_side=b*1.1, cuts=[h*.12], side_glass=[(h*.14, h*.52)], top_glass=[(h*.32, h*.68)])
    street("street_sedan", 1.46, 4.7, 1.82, 1.0, sed, .33); street("street_suv", 1.72, 4.65, 1.88, 1.05, suv, .36); street("street_hatch", 1.50, 4.1, 1.76, 1.0, suv, .31); street("street_van", 2.05, 5.2, 1.98, .95, van, .35)
