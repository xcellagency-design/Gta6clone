"""Original pedestrian models, generated in Blender (bpy) and exported to GLB.

  python tools/blender/build_people.py          (needs `pip install bpy`)

Every body is lofted from the numbers below; no scan, photo or existing character was used.
Frame as in build_vehicles.py: x left, y up, z forward, metres. All models share one set of joint
heights (hip .93, knee .50, ankle .09, shoulder 1.43, elbow 1.13), because game/shaders/ped.gdshader
bends them. Each vertex carries uv = (region, limb):
  region 0 skin 1 hair 2 top 3 bottoms 4 shoe 5 dark bag 6 umbrella 7 shirt 8 sole 9 phone
  limb   0 trunk 1 left leg 2 right leg 3 left arm 4 right arm 5 head 6 skirt or coat tail 7 held in the right hand
"""
import sys
from pathlib import Path
import bpy, numpy as np
sys.path.insert(0, str(Path(__file__).parent))
from build_vehicles import pchip

OUT = Path("assets/people"); P = []  # parts: (verts, faces, region, limb)

def grid(V, n, m, region, limb, cap0=True, cap1=True, flip=False):
    """n rings of m points"""
    V = V.reshape(-1, 3); F = [(i*m+j, i*m+(j+1) % m, (i+1)*m+(j+1) % m, (i+1)*m+j) for i in range(n-1) for j in range(m)]; V = list(V)
    for on, r, rev in ((cap0, 0, True), (cap1, n-1, False)):
        if on: k = len(V); V.append(np.mean(V[r*m:(r+1)*m], 0)); F += [((r*m+(j+1) % m, r*m+j, k) if rev else (r*m+j, r*m+(j+1) % m, k)) for j in range(m)]
    P.append((np.array(V, float), [f[::-1] for f in F] if flip else F, region, limb))

def tube(keys, region, limb, n=16, m=16, e=2.2, fold=0.0, seed=0, caps=(True, True)):
    """Vertical loft. keys: (y, cx, cz, rx, front rz, back rz) from the bottom up."""
    k = np.array(keys, float); f = [pchip(k[:, 0], k[:, i]) for i in range(1, 6)]; ys = np.linspace(k[0, 0], k[-1, 0], n); a = np.linspace(0, 2*np.pi, m, endpoint=False); s, c = np.sin(a), np.cos(a); rng = np.random.default_rng(seed); ph = rng.uniform(0, 6.28, 6); V = np.zeros((n, m, 3))
    sx = np.sign(s)*np.abs(s)**(2/e); cz = np.sign(c)*np.abs(c)**(2/e)
    for i, y in enumerate(ys):
        cx, z0, rx, rf, rb = (float(g(y)) for g in f); w = 1+fold*(np.sin(y*46+ph[0]+2*np.sin(a+ph[1]))*.5+np.sin(y*83+ph[2]+3*np.sin(a*2+ph[3]))*.35+np.sin(a*5+ph[4]+y*9)*.3)
        V[i] = np.stack([cx+rx*sx*w, np.full(m, y)+0*a, z0+np.where(c > 0, rf, rb)*cz*w], 1)
    grid(V, n, m, region, limb, *caps, flip=True)

def ball(c, r, region, limb, n=8, m=12):
    t = np.linspace(-np.pi/2, np.pi/2, n+2)[1:-1]; a = np.linspace(0, 2*np.pi, m, endpoint=False)
    grid(np.array([[(c[0]+r[0]*np.cos(q)*np.sin(b), c[1]+r[1]*np.sin(q), c[2]+r[2]*np.cos(q)*np.cos(b)) for b in a] for q in t]), n, m, region, limb, flip=True)

def sweep(pts, r, region, limb, m=8, flat=1.0):
    p = np.array(pts, float); t = np.gradient(p, axis=0); t /= np.linalg.norm(t, axis=1)[:, None]; V = []; up = np.array([0, 0, 1.0]) if abs(t[0][2]) < .8 else np.array([1.0, 0, 0]); r = np.broadcast_to(r, len(p))
    for q, d, rr in zip(p, t, r): u = np.cross(up, d); u /= np.linalg.norm(u); v = np.cross(d, u); V += [q+rr*(np.cos(b)*u+np.sin(b)*v*flat) for b in np.linspace(0, 2*np.pi, m, endpoint=False)]
    grid(np.array(V), len(p), m, region, limb, flip=False)

# ---- head: an egg pushed about by soft bumps

HC = np.array([0, 1.632, .016])
def head_point(a, q, w=1.0, jaw=1.0, grow=0.0):
    """a: angle from the front towards the left, q: latitude"""
    x, y, z = np.cos(q)*np.sin(a), np.sin(q), np.cos(q)*np.cos(a); rx, ry, rz = .073*w, .122, .094
    X = x*rx*(1-.30*jaw*max(0, -y)**1.5); Y = y*ry; Z = z*rz*(1-.10*max(0, -y)); g = lambda px, py, sx, sy: np.exp(-((abs(X)-px)/sx)**2-((Y-py)/sy)**2)*max(0, z)**.7
    if z > 0:
        Z += .024*g(0, -.020, .010, .022)+.010*g(0, .000, .009, .030)-.012*g(.030, .012, .015, .012)+.006*g(.022, .034, .030, .009)+.007*g(0, -.058, .022, .009)+.010*g(0, -.098, .024, .018)+.004*g(.042, -.016, .016, .018)-.003*g(0, -.046, .02, .006)
    n = np.array([x/rx, y/ry, z/rz]); n /= np.linalg.norm(n); return HC+[X, Y, Z]+n*grow

def head(w, jaw, hair, cap=False):
    m, n = 32, 22; A = np.linspace(0, 2*np.pi, m, endpoint=False); Q = np.linspace(-1.45, 1.45, n)
    grid(np.array([[head_point(a, q, w, jaw) for a in A] for q in Q]), n, m, 0, 5, flip=True)
    for s in (1, -1): ball((s*.0745*w, HC[1]-.004, HC[2]-.008), (.008, .030, .018), 0, 5, 6, 10)
    tube([(1.43, 0, -.014, .070, .058, .064), (1.48, 0, -.010, .058, .053, .060), (1.52, 0, -.004, .053, .050, .056), (1.58, 0, .002, .050, .050, .060)], 0, 5, 8, 16, 2)
    def shell(low_front, low_back, th, region, seed):
        r = np.random.default_rng(seed).uniform(0, 6.28, 4); V = []
        for q in np.linspace(-1.0, 1.45, 24):
            for a in A:
                f = .5+.5*np.cos(a); line = low_back+(low_front-low_back)*f**.8+.16*np.exp(-((abs(((a+np.pi) % (2*np.pi))-np.pi)-1.05)/.22)**2)*-1; k = np.clip((q-line)/.16, -1, 1); g = th*(k if k > 0 else k*.8)*(1+.22*np.sin(a*7+r[0]+q*3)*np.cos(q*5+r[1])); V.append(head_point(a, q, w, jaw, g))
        grid(np.array(V), 24, m, region, 5, flip=True)
    if cap:
        shell(.42, .02, .017, 5, 3); V = []
        for r_ in (0, 1):
            for a in np.linspace(-1.1, 1.1, 14): b = head_point(a, .40, w, jaw, .016); V.append(b+np.array([0, -.012*r_-.010*abs(np.sin(a))*r_, .072*np.cos(a)*r_]))
        V = np.array(V); lo = V+[0, -.006, 0]; W = np.vstack([V, lo]); f = [(j, j+1, 15+j, 14+j) for j in range(13)]; P.append((W, f+[tuple(28+t for t in q[::-1]) for q in f]+[(14+j, 15+j, 43+j, 42+j) for j in range(13)], 5, 5)); shell(.0, -.42, .008, 1, 4)
    elif hair == "short": shell(.62, -.42, .018, 1, 5)
    elif hair == "bun": shell(.56, -.50, .015, 1, 6); ball((0, 1.68, -.110), (.040, .038, .038), 1, 5)
    elif hair == "long":
        shell(.60, -.70, .022, 1, 7); tube([(1.34, 0, -.110, .066, .006, .018), (1.42, 0, -.100, .084, .028, .028), (1.54, 0, -.062, .090, .035, .050), (1.64, 0, -.042, .084, .030, .060), (1.68, 0, -.036, .068, .020, .058)], 1, 5, 14, 20, 2.3, .03, 8)

# ---- body

def limbs(o):
    L = o["leg"]; A = o["arm"]; sh = o["shoulder"]
    for s, leg, arm in ((1, 1, 3), (-1, 2, 4)):
        x = s*.088; flare = o.get("cuff", .062)
        tube([(.075, x*1.02, -.012, flare, flare+.004, flare+.008), (.16, x*1.02, -.012, flare*.98, flare, flare+.006), (.33, x*1.02, -.014, .060*L, .058*L, .070*L), (.50, x, .004, .061*L, .064*L, .058*L), (.70, x*.98, .004, .078*L, .080*L, .076*L), (.86, x*.95, -.004, .088*L, .090*L, .092*L), (.95, x*.9, -.006, .080*L, .085*L, .090*L)], 3, leg, 26, 18, 2.2, .022, 11+leg)
        # shoe: sections along z
        Z = [-.085, -.075, -.045, 0, .05, .10, .145, .175, .185]; W = [.018, .031, .036, .035, .040, .046, .043, .028, .010]; H = [.060, .082, .096, .100, .080, .060, .048, .036, .024]; V = []
        for z, w, h in zip(Z, W, H): V += [(x*1.02+s*.004+w*np.sin(b)*(1 if np.cos(b) < .2 else .86), .012+(h-.012)*max(0, np.cos(b))**.7, z) for b in np.linspace(-np.pi*.62, np.pi*.62, 13)]
        grid(np.array(V), len(Z), 13, 4, leg)
        V = []
        for z, w in zip(Z, W): V += [(x*1.02+s*.004+(w+.004)*c_, y_, z*1.02) for c_, y_ in ((-1, .0), (-1, .021), (1, .021), (1, .0))]
        grid(np.array(V), len(Z), 4, 8, leg)
        xe, xw = s*(sh+.028), s*(sh+.040)
        tube([(.855, xw, .012, .036*A, .036*A, .036*A), (.95, s*(sh+.036), .006, .040*A, .041*A, .040*A), (1.13, xe, -.004, .045*A, .046*A, .048*A), (1.28, s*(sh+.012), -.005, .050*A, .055*A, .055*A), (1.35, s*(sh+.002), -.006, .053*A, .062*A, .062*A), (1.40, s*(sh-.014), -.008, .048*A, .058*A, .058*A), (1.428, s*(sh-.034), -.010, .034*A, .042*A, .042*A), (1.440, s*(sh-.052), -.012, .012*A, .018*A, .018*A)], 2, arm, 26, 16, 2.1, .030, 21+arm)
        tube([(.690, xw-s*.006, .030, .007, .016, .014), (.715, xw-s*.004, .028, .011, .030, .026), (.755, xw, .022, .014, .036, .030), (.800, xw, .016, .015, .036, .032), (.840, xw, .012, .020, .024, .024), (.880, xw, .010, .022, .024, .024)], 0, arm, 12, 12, 2.3)
        sweep([(xw-s*.004, .815, .040), (xw-s*.010, .790, .060), (xw-s*.013, .765, .066), (xw-s*.013, .748, .064)], [.011, .011, .010, .006], 0, arm, 7)

def trunk(o):
    c, w, h, sh, d = o["chest"], o["waist"], o["hip"], o["shoulder"], o["depth"]; hem = o["hem"]; b = o.get("bust", 0)
    tube([(.79, 0, -.004, .10, .05, .06), (.83, 0, -.004, h*.93, .090*d, .100*d), (.92, 0, -.006, h, .108*d, .120*d), (1.02, 0, -.002, w+.004, .100*d, .100*d), (1.08, 0, 0, w-.01, .09*d, .09*d)], 3, 0, 12, 26, 2.4, .010, 1)
    top = [(1.06, 0, .002, w+.016, .108*d+.008, .104*d), (1.16, 0, .002, (w+c)/2+.012, .114*d+.01, .110*d), (1.28, 0, .000, c+.010, (.124+b)*d, .120*d), (1.35, 0, -.005, sh+.004, .114*d, .118*d), (1.40, 0, -.010, sh-.022, .096*d, .106*d), (1.435, 0, -.013, sh*.66, .078, .090), (1.465, 0, -.013, .086, .066, .076), (1.492, 0, -.012, .068, .058, .066)]
    if o.get("coat"):
        tube([(.93, 0, 0, w+.022, .112*d+.010, .110*d+.004), (1.0, 0, .002, w+.018, .110*d+.008, .106*d+.002)]+top, 2, 0, 24, 30, 2.4, .014, 2); tube([(o["coat"], 0, .004, h+.050, .150*d, .156*d), (.75, 0, .002, h+.036, .136*d, .142*d), (.88, 0, 0, h+.026, .122*d, .128*d), (.96, 0, 0, w+.024, .114*d+.010, .112*d+.004)], 2, 6, 18, 30, 2.4, .022, 3, (False, True))
    else: tube([(hem, 0, 0, h+.014, .118*d+.004, .126*d), (hem+.035, 0, 0, h+.022, .124*d+.006, .132*d), (.98, 0, 0, max(w+.018, h+.004), .114*d+.008, .112*d)]+top, 2, 0, 28, 30, 2.4, .020, 2)
    # collar, zip or placket
    a = np.linspace(-2.5, 2.5, 18); sweep([(.066*np.sin(t), 1.486+.014*np.cos(t)*-1, -.010+.064*np.cos(t)) for t in np.linspace(.25, 2*np.pi-.25, 24)], .014, 2 if not o.get("shirt") else 7, 0, 8)
    if o.get("hood"): ball((0, 1.475, -.098), (.105, .060, .055), 2, 0, 10, 18)
    if o.get("pack"):
        tube([(1.02, 0, -.175, .115, .055, .050), (1.06, 0, -.180, .140, .065, .070), (1.25, 0, -.185, .145, .070, .080), (1.38, 0, -.175, .125, .060, .055), (1.43, 0, -.165, .080, .040, .030)], 5, 0, 14, 20, 3.4, .008, 9)
        for s in (1, -1): sweep([(s*.10, 1.07, -.11), (s*(c+.012), 1.16, -.02), (s*.125, 1.24, .118*d+.012), (s*.112, 1.36, .106*d+.010), (s*.100, 1.462, .02), (s*.098, 1.44, -.085), (s*.09, 1.38, -.13)], .017, 5, 0, 8)
    if o.get("bag"):
        x = -(h+.075); tube([(.80, x, -.01, .035, .13, .13), (.84, x, -.01, .048, .14, .14), (.98, x, -.01, .042, .13, .13), (1.02, x, -.01, .020, .12, .12)], 5, 0, 10, 20, 4)
        sweep([(x, 1.00, .10), (-h*.75, 1.10, .135*d), (-.02, 1.27, (.130+b)*d+.012), (.09, 1.40, .100*d+.006), (.115, 1.462, 0), (.09, 1.42, -.100*d), (-.03, 1.26, -.124*d-.008), (-h*.8, 1.08, -.118*d-.010), (x, 1.00, -.12)], .010, 5, 0, 6)

def held(sh):
    """Phone and umbrella rest in the right hand; the shader hides what is not in use."""
    x = -(sh+.040); V = np.array([(x+i, .742+j, .072+k) for i in (-.036, .036) for j in (-.074, .074) for k in (-.004, .004)]); P.append((V, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], 9, 7))
    # umbrella, upright, with the grip at the origin of the hand
    sweep([(0, -.10, 0), (0, .2, 0), (0, .55, 0), (0, .80, 0)], .007, 6, 7, 6); m = 32; V = []
    for r in np.linspace(.02, 1, 8): V += [(.52*r*np.sin(b), .78-.20*r**2-.022*r*abs(np.sin(b*4))+.0, .52*r*np.cos(b)) for b in np.linspace(0, 2*np.pi, m, endpoint=False)]
    V = np.array(V); F = [(i*m+j, i*m+(j+1) % m, (i+1)*m+(j+1) % m, (i+1)*m+j) for i in range(7) for j in range(m)]; P.append((np.vstack([V, V-[0, .004, 0]]), [f[::-1] for f in F]+[tuple(8*m+t for t in f) for f in F], 6, 7))

MODELS = [
    dict(chest=.165, waist=.150, hip=.158, shoulder=.180, depth=1.0, leg=1.0, arm=1.0, hem=.845, head=(1.0, 1.0, "short"), shirt=True),
    dict(chest=.145, waist=.128, hip=.158, shoulder=.158, depth=.94, leg=.90, arm=.86, hem=.88, coat=.56, bust=.022, cuff=.050, head=(.95, 1.25, "long")),
    dict(chest=.170, waist=.158, hip=.160, shoulder=.184, depth=1.05, leg=1.03, arm=1.10, hem=.825, cuff=.068, hood=True, pack=True, head=(1.0, 1.0, "short")),
    dict(chest=.146, waist=.130, hip=.162, shoulder=.158, depth=.95, leg=.93, arm=.90, hem=.89, bust=.024, cuff=.052, bag=True, head=(.95, 1.2, "bun"), shirt=True),
    dict(chest=.176, waist=.176, hip=.170, shoulder=.180, depth=1.14, leg=1.05, arm=1.06, hem=.86, coat=.62, cuff=.070, head=(1.03, .8, "short", True)),
]

def build(i, o):
    global P
    P = []; limbs(o); trunk(o); head(*o["head"]); held(o["shoulder"]); bpy.ops.wm.read_factory_settings(use_empty=True); V, F, U = [], [], []; k = 0
    for v, f, r, l in P: V.append(v); F += [[int(t)+k for t in q] for q in f]; U += [(r, l)]*len(f); k += len(v)
    V = np.vstack(V); me = bpy.data.meshes.new("person%d" % i); me.from_pydata([(x, -z, y) for x, y, z in V], [], F); mat = bpy.data.materials.new("person"); me.materials.append(mat); uv = me.uv_layers.new(name="UVMap")
    for p, (r, l) in zip(me.polygons, U):
        p.use_smooth = r != 9
        for li in p.loop_indices: uv.data[li].uv = (r, 1-l)
    ob = bpy.data.objects.new("person%d" % i, me); bpy.context.collection.objects.link(ob); ob.select_set(True); bpy.context.view_layer.objects.active = ob; OUT.mkdir(parents=True, exist_ok=True)
    for tail, ratio in (("", 1), ("_far", .17)):
        if ratio < 1: d = ob.modifiers.new("d", "DECIMATE"); d.ratio = ratio
        bpy.ops.export_scene.gltf(filepath=str(OUT/("person%d%s.glb" % (i, tail))), export_format="GLB", use_selection=True, export_yup=True, export_apply=True, export_animations=False)
    print("person%d: %d triangles, height %.2f" % (i, sum(len(p.vertices)-2 for p in me.polygons), V[:, 1].max()))

if __name__ == "__main__":
    for i, o in enumerate(MODELS): build(i, o)
