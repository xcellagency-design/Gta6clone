"""The mid-engine V10 prototype -> assets/vehicles/v10.glb and its wheels.

  python tools/blender/build_v10.py          (needs `pip install bpy`, Python 3.13)

Layout, rear lamp signature, quad exhaust, louvres and wheel positions come from the VS03 fit
model; the body, cabin and wheels are rebuilt here on the same parametric body as the Vesper.
Working name only: maker, model name and badge are for the creative director to choose.
No real vehicle was used as a reference mesh. Design frame: see build_vehicles.py."""
import math, sys
from pathlib import Path
import numpy as np
sys.path.insert(0, str(Path(__file__).parent)); import bpy, bmesh, build_vehicles as V
from build_vehicles import box_part, lathe, obj, export, pchip, Body, OUT
AX, HT, R, W, HUB, BUMP = 1.32, .82, .34, .30, .34, .065    # axle z, half track, tyre radius and width, hub height, bump travel
ARCH_Y, ARCH = .386, .402

class Wedge(Body):
    """Section with a tucked waist and a crease above it; `tuck` fades to nothing at the wheels."""
    def lower(s, z, n):
        f = {k: float(v(z)) for k, v in s.f.items()}; hw, yb, ys, yt, tk = f["hw"], f["bot"], f["belt"], f["top"], f["tuck"]; H = ys-yb
        pts = [(0, yb), (hw*.80, yb), (hw*.945-tk*.4, yb+.030), (hw*.965-tk*.8, yb+H*.20), (hw*.970-tk, yb+H*.42), (hw, yb+H*.70), (hw*.990, yb+H*.86), (hw*.940, ys-H*.010), (hw*.80, ys-(ys-yt)*.10+.002), (hw*.60, ys*.42+yt*.58), (hw*.36, yt), (0, yt+.012)]
        u = np.array([0, .10, .16, .25, .38, .53, .61, .69, .76, .84, .92, 1]); U = np.unique(np.concatenate([np.linspace(0, .10, 3), np.linspace(.10, .53, n*2//3), np.linspace(.53, .69, n//3), np.linspace(.69, 1, n//2)]).round(5)); p = np.array(pts)
        return np.column_stack([.6*pchip(u, p[:, i])(U)+.4*np.interp(U, u, p[:, i]) for i in (0, 1)]), U   # part straight between the design points, so creases read as creases

P = dict(section=Wedge, z=0, axles=(AX, -AX), arch=ARCH, wheel_y=ARCH_Y, track=HT*2, well=True, arch_u=.70,
  zs=[-2.20, -2.14, -1.98, -1.70, -AX, -.95, -.60, -.10, .45, .92, AX, 1.68, 1.93, 2.10, 2.20, 2.25],
  curves=dict(hw=[.865, .925, .965, .992, 1.004, .995, .968, .935, .928, .958, .990, .965, .900, .800, .680, .560],
              bot=[.30, .24, .20, .17, .150, .130, .125, .125, .125, .125, .130, .135, .135, .14, .155, .19],
              belt=[.800, .838, .862, .872, .868, .842, .800, .752, .737, .772, .826, .742, .630, .545, .480, .425],
              top=[.80, .835, .855, .860, .855, .835, .81, .79, .775, .745, .690, .625, .560, .505, .465, .42],
              tuck=[0, 0, 0, 0, 0, .030, .075, .085, .070, .020, 0, 0, 0, 0, 0, 0]),
  cuts=[.72, -.52, 1.02, 1.86, -1.80, -1.98, -.56, -.90],
  panels=dict(hood=lambda x, y, z, u: u > .735 and 1.02 < z < 1.86, door=lambda x, y, z, u: .16 < u < .69 and -.52 < z < .72, front_bumper=lambda x, y, z, u: z > 1.86 and u >= .10,
              rear_bumper=lambda x, y, z, u: z < -1.98 and u >= .10, sill=lambda x, y, z, u: .10 < u < .165 and -.90 < z < .92),
  zones=[("trim", lambda x, y, z, u: .10 < u < .17 and (z > 1.90 or z < -1.98))], smooth=24,
  open=(-.62, 1.00), open_u=.775,
  cabin=dict(z=[-1.86, -1.50, -1.10, -.70, -.35, 0, .32, .66, .92, 1.05], top=[.868, .940, 1.035, 1.120, 1.160, 1.166, 1.125, .985, .835, .755],
             hw_base=[.60, .70, .775, .800, .812, .815, .812, .795, .765, .70], hw_top=[.40, .44, .48, .515, .54, .545, .545, .55, .575, .60], h=.40, min_side=.905,
             cuts=[-.52, -.46, .72, -.60], side_glass=[(-.46, .72)], pillar=[(-.52, -.46)], top_glass=[(.10, 1.03), (-1.62, -.72)]))

def bar(name, pts, r, mat, root, n=8, flat=1.):
    """Bar through points; `flat` squashes its height."""
    Q = np.array(pts, float); v, f = [], []
    for i, p in enumerate(Q):
        t = Q[min(i+1, len(Q)-1)]-Q[max(i-1, 0)]; t /= np.linalg.norm(t); up = np.array([0, 1., 0]) if abs(t[1]) < .9 else np.array([0, 0, 1.]); a = np.cross(up, t); a /= np.linalg.norm(a); b = np.cross(t, a)
        v += [tuple(p+r*(a*math.cos(q)+b*flat*math.sin(q))) for q in np.linspace(0, 2*math.pi, n, endpoint=False)]
    f = [(i*n+j, i*n+(j+1) % n, (i+1)*n+(j+1) % n, (i+1)*n+j) for i in range(len(Q)-1) for j in range(n)]+[tuple(range(n))[::-1], tuple((len(Q)-1)*n+j for j in range(n))]
    return fix(obj(name, v, f, mat, root, 50))
def fix(o):
    bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(o.data); bm.free(); return o
def plate(name, pts, d, mat, root, smooth=30):
    """Closed solid from an outline (list of points) pushed along d."""
    n = len(pts); v = list(pts)+[tuple(np.add(p, d)) for p in pts]
    return fix(obj(name, v, [tuple(range(n)), tuple(range(n, 2*n))[::-1]]+[(i, (i+1) % n, n+(i+1) % n, n+i) for i in range(n)], mat, root, smooth))
def grid(name, rows, mat, root, smooth=40, close=False):
    n = len(rows[0]); v = [p for r_ in rows for p in r_]; f = [(i*n+j, i*n+(j+1) % n, (i+1)*n+(j+1) % n, (i+1)*n+j) for i in range(len(rows)-1) for j in range(n if close else n-1)]
    if close: f += [tuple(range(n))[::-1], tuple((len(rows)-1)*n+j for j in range(n))]
    return obj(name, v, f, mat, root, smooth)

def car():
    V.reset(); r = V.build_body("v10", P); S = Wedge(P); sf = lambda k, z: float(S.f[k](z))
    def side(z, u):  # point on the body skin
        s, U = S.lower(z, 28); return float(np.interp(u, U, s[:, 0])), float(np.interp(u, U, s[:, 1]))
    def patch(name, sd, edge, mat, lift=.003, n=22, m=7, rim=None):
        """Sheet that follows the body skin between the outlines edge(t) -> (z, u) lower and upper; crisp edges at any angle."""
        rows = []
        for t in np.linspace(0, 1, n):
            (z0, u0), (z1, u1) = edge(t); row = []
            for w in np.linspace(0, 1, m): z = z0+(z1-z0)*w; x, y = side(z, u0+(u1-u0)*w); row.append((sd*(x+lift), y+lift*.6, z+(lift if z > 1.4 else 0)))
            rows.append(row)
        o = grid(name, rows, mat, r, 60); want = sd
        if sum(q.normal.x*q.area for q in o.data.polygons)*want < 0: o.data.flip_normals()
        if rim:
            loop = rows[0]+[w[-1] for w in rows[1:]]+rows[-1][::-1][1:]+[w[0] for w in rows[::-1][1:]]; bar(name+"_rim", loop, rim[0], rim[1], r, 6)
        return rows
    # wheel wells: a cylinder that narrows toward the car's middle, so the bonnet can stay low above it
    for a, prof in ((AX, [(.965, ARCH), (.77, ARCH), (.68, .372), (.58, .325), (.50, .28), (.44, .23), (.44, .001)]), (-AX, [(.975, ARCH), (.60, ARCH), (.60, .001)])):
        for sd in (1, -1):
            an = np.linspace(0, math.pi, 25); arc = [[(sd*x, ARCH_Y+q*math.sin(t), a+q*math.cos(t)) for x, q in prof] for t in an]
            rows = [[(x, y0, z) for x, _, z in arc[0]] for y0 in (.13, .25)]+arc+[[(x, y0, z) for x, _, z in arc[-1]] for y0 in (.25, .13)]
            o = grid("well", rows, "under", r, 60); c = o.data.vertices[0].co*0; c.x, c.y, c.z = sd*HT, -a, HUB   # every face looks at the wheel
            for q in o.data.polygons:
                if q.normal.dot(c-q.center) < 0: q.flip()
    for sd in (1, -1):
        # lamp: a dark blade-shaped lens with two light blades and two projectors set into it
        lens = lambda t: ((1.70+.43*t, .640-.075*t+.035*(1-t)**3), (1.70+.40*t, .690+.035*math.sin(math.pi*min(1, .15+t*.85))-.030*t))
        patch("lamp", sd, lens, "bucket", .004, 26, 8, (.0045, "trim"))
        def on(t, w, lift=.008): (z0, u0), (z1, u1) = lens(t); z = z0+(z1-z0)*w; x, y = side(z, u0+(u1-u0)*w); return (sd*(x+lift), y+lift*.8, z+lift)
        bar("drl", [on(t, .16) for t in np.linspace(.10, .97, 14)], .0065, "projector", r, 6); bar("drl2", [on(t, .16+.62*(t-.66)/.31) for t in np.linspace(.66, .97, 6)], .0055, "projector", r, 6)
        for t in (.50, .74):
            x, y, z = on(t, .60, -.004); o = lathe([(-.004, .032), (.010, .031), (.012, .026)], 24, "chrome", "ring", r); o.rotation_euler = (0, 0, math.radians(-90)); o.location = (x, -(z+.004), y)
            o = lathe([(.0, .027), (.010, .024), (.017, .014), (.020, .001)], 24, "projector", "projector", r); o.rotation_euler = (0, 0, math.radians(-90)); o.location = (x, -(z+.004), y)
        patch("marker", sd, lambda t: ((1.71+.075*t, .612-.006*t), (1.71+.075*t, .628-.006*t)), "marker", .003, 5, 2)
        # corner intake with slats
        mouth = lambda t: ((1.98+.255*t, .19), (1.96+.275*t, .52-.10*(1-t)))
        patch("intake", sd, mouth, "grille", .003, 18, 7, (.006, "trim"))
        for k in range(3):
            q = []
            for t in np.linspace(.03, 1, 9): (z0, u0), (z1, u1) = mouth(t); w = .25*(k+1); z = z0+(z1-z0)*w; x, y = side(z, u0+(u1-u0)*w); q.append((sd*(x+.006), y, z+.006))
            bar("slat", q, .0065, "trim", r, 6)
        plate("fang", [(sd*x, y, z) for x, y, z in ((.335, .165, 2.262), (.300, .165, 2.264), (.235, .405, 2.262), (.285, .405, 2.260))], (0, 0, -.05), "paint", r)
        # bonnet vents
        for i in range(4): z = 1.46+i*.055; x, y = side(z, .895); box_part("vent", (sd*x, y+.004, z), (.21, .010, .026), "trim", r, .003)
        # intake behind the door: a dark slot that leans with the shoulder, split by a painted blade
        slot = lambda t: ((-.600-.27*t, .375+.055*t), (-.555-.335*t, .655-.012*t))
        patch("side_intake", sd, slot, "grille", .003, 14, 12, (.006, "trim")); rows = []
        for t in np.linspace(-.12, 1.06, 12):
            z = -.57-.325*t; (xa, ya), (xb, yb) = side(z, .47+.05*t), side(z, .515+.055*t); g = .006+.034*math.sin(math.pi*min(1, max(0, (t+.12)/1.18))); rows.append([(sd*(xa+g), ya, z), (sd*(xb+g+.004), yb, z), (sd*(xb+g-.014), yb, z), (sd*(xa+g-.014), ya, z)])
        fix(grid("side_blade", rows, "paint", r, 40, True))
        # sills, mirrors, handles
        rows = []
        for z in np.linspace(-.90, .91, 14): x = side(z, .16)[0]; rows.append([(sd*(x-.09), .100, z), (sd*(x+.030), .096, z), (sd*(x+.034), .112, z), (sd*(x-.02), .150, z), (sd*(x-.09), .150, z)])
        fix(grid("skirt", rows, "trim", r, 30, True))
        rows = [[(sd*x, .905+ry*math.sin(t)+(x-.96)*.10, .60+dz+rz*math.cos(t)*(1.25 if math.cos(t) > 0 else .55)) for t in np.linspace(0, 2*math.pi, 18, endpoint=False)] for x, ry, rz, dz in ((.895, .020, .030, .02), (.920, .042, .062, .01), (.985, .049, .066, 0), (1.030, .040, .050, -.01), (1.044, .018, .022, -.012))]
        fix(grid("mirror", rows, "paint", r, 60, True)); box_part("mirror_glass", (sd*.968, .905, .563), (.115, .066, .006), "chrome", r, .002)
        bar("mirror_arm", [(sd*.800, .800, .66), (sd*.86, .862, .635), (sd*.93, .885, .61)], .017, "trim", r, 8, .6)
        x, y = side(-.36, .60); box_part("handle", (sd*(x+.001), y, -.36), (.014, .018, .13), "trim", r, .005)
        # flying buttress from the roof edge to the rear deck
        rows = []
        cab = P["cabin"]; ct, cb, cu = (pchip(cab["z"], cab[k]) for k in ("top", "hw_base", "hw_top"))
        def deck(x, z):  # height of the body skin at x, on the upper side
            q, U = S.lower(z, 60); k = U >= .70; return float(np.interp(x, q[k][::-1, 0], q[k][::-1, 1]))
        for z in np.concatenate([np.linspace(-.62, -1.78, 22), [-1.84, -1.90]]):   # stays clear of the skin, then dives through it in one short step
            t = min(1, (-.62-z)/1.16); top = float(ct(z)); xt = float(cu(z))+.004+.105*t; xb = float(cb(z))+.012+.085*min(1, t*2.5); d0 = deck(xt, z); down = .075*max(0, -1.78-z)/.12
            yt = top+.002+.050*math.sin(math.pi*min(1, t*1.15)); yt = yt+(d0+.050-yt)*t**5-down; xm = xt*.45+xb*.55+.012; dm = deck(xm, z); ym = dm+max(.012, .62*(yt+down-dm))-down
            rows.append([(sd*(xt-.055), min(top-.05, d0-.03)-down if t > .8 else top-.05, z), (sd*(xt-.045), yt-.010, z), (sd*(xt-.012), yt, z), (sd*(xt+.012), yt-.008, z), (sd*xm, ym, z), (sd*xb, deck(xb, z)-.012-down, z), (sd*(xb-.06), deck(xb-.06, z)-.05-down, z)])
        fix(grid("buttress", rows, "paint", r, 45, True))
        # tail: lamp blades, exhausts, reflectors
        bar("tail_blade", [(sd*.030, .668, -2.222), (sd*.40, .672, -2.222), (sd*.66, .690, -2.214), (sd*.835, .662, -2.196)], .0125, "taillight", r, 8)
        bar("tail_blade2", [(sd*.52, .628, -2.222), (sd*.70, .640, -2.214), (sd*.80, .622, -2.200)], .007, "taillight", r, 6)
        bar("reverse", [(sd*.42, .560, -2.224), (sd*.56, .562, -2.222)], .009, "reverse", r, 6); bar("tail_ind", [(sd*.60, .592, -2.220), (sd*.74, .598, -2.210)], .006, "marker", r, 6)
        for x in (.500, .640):
            o = lathe([(-.10, .052), (0, .060), (.004, .056), (0, .050), (-.09, .046)], 32, "chrome", "tip", r); o.rotation_euler = (0, 0, math.radians(90)); o.location = (sd*x, 2.225, .345)
            o = lathe([(0, .048), (0, .001)], 24, "under", "tip_in", r); o.rotation_euler = (0, 0, math.radians(90)); o.location = (sd*x, 2.17, .345)
    # nose centre, splitter
    plate("mouth", [(-.29, .165, 2.246), (.29, .165, 2.246), (.225, .385, 2.254), (-.225, .385, 2.254)], (0, 0, .004), "grille", r)
    n = 25; q = []
    for x in np.linspace(-.93, .93, n): z = 2.285-.30*(abs(x)/.93)**2.6; zb = max(z-.30, 1.735); q.append([(x, .098, zb), (x, .098, z), (x, .112, z), (x, .118, zb)])
    fix(grid("splitter", q, "trim", r, 30, True))
    # tail panel, plate, diffuser, wing, engine cover louvres
    plate("tail_panel", [(-.845, .600, -2.197), (-.80, .725, -2.200), (.80, .725, -2.200), (.845, .600, -2.197), (.76, .475, -2.200), (-.76, .475, -2.200)], (0, 0, -.018), "trim", r)
    plate("tail_mesh", [(-.72, .470, -2.200), (.72, .470, -2.200), (.78, .300, -2.196), (-.78, .300, -2.196)], (0, 0, -.010), "grille", r)
    box_part("plate_rear", (0, .545, -2.224), (.31, .155, .012), "plate", r, .003)
    fix(grid("diffuser", [[(-.80, .300, -2.19), (-.80, .125, -1.75), (-.80, .118, -1.75), (-.80, .285, -2.215)], [(.80, .300, -2.19), (.80, .125, -1.75), (.80, .118, -1.75), (.80, .285, -2.215)]], "trim", r, 30, True))
    for x in (-.60, -.36, -.12, .12, .36, .60): plate("fin", [(x-.006, .120, -1.76), (x-.006, .290, -2.20), (x-.006, .270, -2.235), (x-.006, .125, -2.20), (x-.006, .105, -1.80)], (.012, 0, 0), "trim", r)
    q = []
    for x in np.linspace(-.90, .90, 21): k = abs(x)/.90; y, z = .872+.010*k**2-.030*k**8, -2.135+.07*k**3; q.append([(x, y-.022, z+.14), (x, y+.004, z), (x, y+.012, z-.055), (x, y-.004, z-.058), (x, y-.036, z-.02)])
    fix(grid("lip", q, "paint", r, 35, True)); bar("third_brake", [(-.20, .866, -2.196), (.20, .866, -2.196)], .005, "taillight", r, 6)
    cab = P["cabin"]; ct, cu = pchip(cab["z"], cab["top"]), pchip(cab["z"], cab["hw_top"])
    for i in range(7):
        z = -.80-i*.125; y = float(ct(z)); w = float(cu(z))-.035; box_part("louvre", (0, y+.020, z), (w*2, .012, .085), "trim", r, .003).rotation_euler = (0, 0, 0)
    # engine seen through the cover: two cam covers, plenum, bay
    box_part("bay", (0, .52, -1.18), (1.10, .04, 1.10), "under", r, 0)
    for sd in (1, -1): box_part("cam_cover", (sd*.20, .74, -1.18), (.17, .10, .66), "caliper", r, .025).rotation_euler = (0, 0, 0)
    for i in range(5):
        for sd in (1, -1): bar("runner", [(sd*.19, .80, -.94-i*.12), (sd*.10, .855, -.94-i*.12), (sd*.02, .83, -.94-i*.12)], .024, "chrome", r, 8)
    box_part("plenum", (0, .835, -1.18), (.15, .07, .62), "trim", r, .025); box_part("bulkhead", (0, .58, -.62), (1.16, .82, .03), "interior", r, 0)
    cockpit(r); export(r, OUT/"v10.glb"); return r

def cockpit(r):
    D = .345
    for sd in (1, -1):
        x = sd*D; rows = []  # one-piece bucket seat: cushion and back in one curve
        for z, y, w, b in ((.20, .335, .20, .030), (.05, .300, .23, .050), (-.15, .285, .24, .070), (-.28, .330, .24, .090), (-.36, .50, .235, .100), (-.43, .72, .215, .080), (-.475, .875, .125, .030), (-.500, .985, .100, .015)): rows.append([(x+k*w, y+(b if abs(k) > .8 else 0)*(1 if y < .34 else .3), z+(b if abs(k) > .8 else 0)*(0 if y < .34 else .9)) for k in (-1, -.85, -.5, 0, .5, .85, 1)])
        front = rows; back = [[(p[0], p[1]-.075 if i < 4 else p[1]-.01, p[2] if i < 4 else p[2]-.075) for p in q] for i, q in enumerate(rows)]
        fix(grid("seat", [f+b[::-1] for f, b in zip(front, back)], "interior", r, 50, True))
        box_part("arm_rest", (sd*.775, .555, .02), (.07, .05, .50), "interior", r, .015); box_part("belt", (sd*(D+.13), .74, -.415), (.045, .34, .008), "trim", r, 0); box_part("sun_visor", (sd*.29, 1.070, .235), (.30, .010, .10), "headliner", r, .004)
    # dash: a low wing with a hooded binnacle, screen between two vents, high tunnel
    rows = [[(x, y, z-.10*(abs(x)/.80)**2) for y, z in ((.775, .96), (.800, .72), (.792, .575), (.745, .535), (.640, .575), (.60, .70))] for x in np.linspace(-.80, .80, 15)]; o = fix(grid("dash", rows, "interior", r, 50, True))
    box_part("binnacle", (D, .835, .545), (.32, .115, .13), "interior", r, .03); box_part("hood", (D, .899, .515), (.34, .014, .17), "interior", r, .006); box_part("column", (D, .755, .44), (.055, .055, .22), "interior", r, .015)
    box_part("tunnel", (0, .33, -.08), (.21, .32, 1.10), "interior", r, .04); box_part("console", (0, .585, .40), (.19, .26, .20), "interior", r, .03); box_part("selector", (0, .505, .10), (.055, .028, .09), "chrome", r, .008)
    for i in range(3): box_part("toggle", (-.045+.045*i, .605, .288), (.018, .034, .018), "chrome", r, .004)
    for i in range(2): box_part("pedal", (D-.06+i*.13, .30, .78), (.06, .10, .02), "chrome", r, .006)
    box_part("firewall", (0, .48, .97), (.84, .60, .02), "interior", r, 0); box_part("floor", (0, .165, .12), (1.60, .02, 1.40), "interior", r, 0); [box_part("firewall", (sd*.60, .46, .865), (.42, .58, .02), "interior", r, 0) for sd in (1, -1)]; box_part("int_mirror", (0, 1.075, .40), (.20, .050, .022), "trim", r, .010); box_part("int_mirror_g", (0, 1.075, .386), (.185, .038, .003), "chrome", r, 0)
    for x in (-.66, -.16, .16, .66): box_part("air_vent", (x, .755, .535-.10*(abs(x)/.80)**2), (.11, .036, .010), "grille", r, .003)
    def face(nm, c, w, h, tilt, mat):
        t = math.radians(tilt); v = [(c[0]+sx*w/2, c[1]+sy*h/2*math.cos(t), c[2]+sy*h/2*math.sin(t)) for sx, sy in ((1, -1), (-1, -1), (-1, 1), (1, 1))]; o = obj(nm, v, [(0, 1, 2, 3)], mat, r); me = o.data; uvl = me.uv_layers.new()
        for l in me.loops: q = me.vertices[l.vertex_index].co; uvl.data[l.index].uv = ((c[0]+w/2-q.x)/w, (q.z-(c[1]-h/2*math.cos(t)))/(h*math.cos(t)))
        if me.polygons[0].normal.y < 0: me.flip_normals()
    face("gauge", (D, .838, .474), .29, .100, 14, "gauge"); face("screen", (0, .700, .285), .165, .094, 12, "screen"); box_part("screen_back", (0, .700, .300), (.185, .112, .016), "trim", r, .005)
    piv = bpy.data.objects.new("steering_wheel", None); bpy.context.collection.objects.link(piv); piv.parent = r; piv.location = (D, -.325, .770); piv.rotation_euler = (math.radians(-68), 0, 0)
    n, m = 36, 8; v = []  # flat-bottomed rim
    for a in np.linspace(0, 2*math.pi, n, endpoint=False):
        x, z = .172*math.cos(a), max(-.128, .165*math.sin(a)); u = np.array([math.cos(a), math.sin(a)])
        v += [(x+.0145*math.cos(b)*u[0], .0145*math.sin(b), z+.0145*math.cos(b)*u[1]) for b in np.linspace(0, 2*math.pi, m, endpoint=False)]
    obj("rim_ring", v, [(i*m+j, i*m+(j+1) % m, ((i+1) % n)*m+(j+1) % m, ((i+1) % n)*m+j) for i in range(n) for j in range(m)], "interior", piv, 60)
    box_part("sw_hub", (0, 0, -.005), (.12, .035, .085), "interior", piv, .012); box_part("sw_spoke", (0, 0, .005), (.32, .016, .030), "trim", piv, .005); box_part("sw_spoke2", (0, 0, -.08), (.05, .016, .10), "trim", piv, .005)
    for sd in (1, -1): box_part("paddle", (sd*.105, .038, .035), (.075, .006, .075), "chrome", piv, .003)

if __name__ == "__main__":
    car()
    for nm, sp, st in (("v10_y7", 7, "split"), ("v10_mesh10", 10, "mesh"), ("v10_solid5", 5, "solid")): V.reset(); export(V.wheel(nm, R, W, .252, sp, True, st), OUT/f"wheel_{nm}.glb")
