// The night test track: a made-up piece of city on a grid. Pure data and collisions, runs in Node.
// Avenues run along z every 110 m, streets along x every 72 m. Not a real place.
export const AV = 110, ST = 72, AHW = 10, SHW = 6, WALK = 4, KMAX = 2, JMAX = 20;
export const BX = 3 * AV - 8, BZ = (JMAX + 1) * ST - 8, LAMP = 24, EL = 1;   // edge of the drivable area, lamp spacing, avenue with the elevated line
const rng = (s) => () => ((s = Math.imul(s ^ (s >>> 15), 2246822519) + 0x6d2b79f5 | 0), ((s ^ (s >>> 13)) >>> 0) / 4294967296);
const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);

/** The open lot for drifting: two blocks and the street between them. */
export const LOT = { x0: -AV + AHW, x1: -AHW, z0: -ST + SHW, z1: ST - SHW, cx: -AV / 2, cz: 0, r: 9 };
export const isLot = (k, j) => k === -1 && (j === -1 || j === 0);
export const blockRect = (k, j) => ({ x0: k * AV + AHW, x1: (k + 1) * AV - AHW, z0: j * ST + SHW, z1: (j + 1) * ST - SHW });

export function makeWorld(seed = 7) {
  const blocks = [], buildings = [], props = [], lamps = [], cars = [], signs = [], escapes = [], tanks = [], columns = [];
  for (let k = -KMAX - 1; k <= KMAX; k++) for (let j = -JMAX - 1; j <= JMAX; j++) {
    const r = rng(seed * 7919 + (k + 9) * 131 + (j + 40) * 7177), b = blockRect(k, j), lot = isLot(k, j); r(); r(); blocks.push({ k, j, ...b, lot });
    const near = Math.exp(-(((j + .5) * ST / 620) ** 2)), core = near * (1 - Math.abs(k + .5) * .12);
    if (!lot) {
      const ix0 = b.x0 + WALK, ix1 = b.x1 - WALK, iz0 = b.z0 + WALK - 1, iz1 = b.z1 - WALK + 1, dep = 24 + r() * 8;
      for (const side of [0, 1]) { let z = iz0; while (z < iz1 - 5) { let w = 11 + r() * 13; if (iz1 - z - w < 9) w = iz1 - z; const tower = r() < .10 + core * .30, h = tower ? 38 + r() * 70 * core + r() * 18 : 13 + r() * 17 + core * 10, x0 = side ? ix1 - dep : ix0; const q = { x: x0 + dep / 2, z: z + w / 2, w: dep, d: w - .02, h, seed: r(), style: tower ? 2 + Math.floor(r() * 2) : Math.floor(r() * 2.6), face: side ? 1 : -1 }; buildings.push(q);
        if (w > 9 && r() < .80) signs.push({ x: side ? ix1 + .16 : ix0 - .16, z: q.z, y: 4.35, w: Math.min(w * .72, 9), h: 1.1, dir: side ? 1 : -1, id: Math.floor(r() * 24) }); if (r() < .42) signs.push({ x: side ? ix1 + .75 : ix0 - .75, z: z + 1.2 + r() * (w - 3), y: 6.5 + r() * 2, w: 1.15, h: 3.5, dir: side ? 1 : -1, blade: true, id: Math.floor(r() * 8) });
        if (!tower && h < 32 && r() < .55) escapes.push({ x: side ? ix1 : ix0, z: q.z + (r() - .5) * w * .3, h, dir: side ? 1 : -1 }); if (!tower && r() < .35) tanks.push({ x: q.x + (r() - .5) * 8, z: q.z, y: h }); z += w; } }
      const mx0 = ix0 + dep + .5, mx1 = ix1 - dep - .5; for (const side of [0, 1]) { let x = mx0; const d = 15 + r() * 5; while (x < mx1 - 4) { let w = 6.5 + r() * 6; if (mx1 - x - w < 6) w = mx1 - x; buildings.push({ x: x + w / 2, z: side ? iz1 - d / 2 : iz0 + d / 2, w: w - .02, d, h: 10 + r() * 9, seed: r(), style: Math.floor(r() * 2), face: 0 }); x += w; } }
    }
    // pavement furniture and parked cars, on the avenue sides
    for (const side of [0, 1]) { const x = side ? b.x1 : b.x0, s = side ? -1 : 1; if (Math.abs(x) > BX + 6) continue;
      for (let z = Math.ceil(b.z0 / LAMP) * LAMP; z <= b.z1; z += LAMP) if (z > b.z0 + 1.5 && z < b.z1 - 1.5) lamps.push({ x: x + s * .7, z, dir: -s });
      if (lot) continue; for (let n = 0; n < 5; n++) { const z = b.z0 + 5 + r() * 50, t = ['bin', 'hydrant', 'news', 'bags', 'sign'][Math.floor(r() * 5)]; props.push({ t, x: x + s * (t === 'bags' ? 1.0 : 1.1), z, a: r() * 6.28 }); }
      for (let z = b.z0 + 9; z < b.z1 - 9; z += 6.4) if (r() < .40) cars.push({ x: x - s * 1.35, z: z + r() * .6, a: s > 0 ? 0 : Math.PI, m: r() < .6 ? 0 : 1, c: r() }); }
  }
  // the lot: a slalom, a ring of cones and barrels at the corners
  for (let i = 0; i < 9; i++) props.push({ t: 'cone', x: LOT.x1 - 16, z: -52 + i * 13, a: 0 }); for (let i = 0; i < 28; i++) { const a = i / 28 * 6.2832; props.push({ t: 'cone', x: LOT.cx + Math.sin(a) * 26, z: LOT.cz + Math.cos(a) * 26, a: 0 }); }
  for (const [x, z] of [[LOT.x0 + 7, LOT.z0 + 7], [LOT.x0 + 7, LOT.z1 - 7]]) for (let i = 0; i < 7; i++) props.push({ t: 'barrel', x: x + (i % 3) * .75, z: z + Math.floor(i / 3) * .75, a: i });
  for (let z = -BZ + 30; z < BZ - 20; z += 18) { const c = z - Math.round(z / ST) * ST; if (Math.abs(c) < SHW + 2.5) continue; for (const s of [-1, 1]) columns.push({ x: EL * AV + s * 6.4, z, r: .36 }); }
  const w = { blocks, buildings, props, lamps, cars, signs, escapes, tanks, columns }; index(w); return w;
}
const CELL = 24, key = (x, z) => (Math.floor(x / CELL) + 64) * 4096 + Math.floor(z / CELL) + 512;
function index(w) { const m = (w.grid = new Map()), add = (o) => { const k = key(o.x, o.z); if (!m.has(k)) m.set(k, []); m.get(k).push(o); }; for (const p of w.props) { p.kind = 'prop'; p.r = { cone: .22, barrel: .32, bin: .34, hydrant: .2, news: .32, bags: .45, sign: .08 }[p.t]; p.down = false; add(p); } for (const l of w.lamps) add({ x: l.x, z: l.z, r: .14, kind: 'post' }); for (const c of w.columns) add({ ...c, kind: 'post' }); for (const c of w.cars) for (const o of [-1.35, 0, 1.35]) add({ x: c.x, z: c.z + o, r: .86, kind: 'post', car: true }); add({ x: LOT.cx, z: LOT.cz, r: 5, kind: 'post' }); }
export function near(w, x, z) { const out = []; for (let i = -1; i <= 1; i++) for (let k = -1; k <= 1; k++) { const l = w.grid.get(key(x + i * CELL, z + k * CELL)); if (l) out.push(...l); } return out; }

const HULL = [[1.5, .80], [0, .90], [-1.5, .82]];
/** Keeps the car out of walls and posts, knocks over loose props. Returns the hits of this step. */
export function collide(s, w) {
  const hits = []; const sn = Math.sin(s.h), cs = Math.cos(s.h); let list = null;
  const solve = (ox, oz, nx, nz, depth, e = .18) => {
    s.x += nx * depth; s.z += nz * depth; let vx = s.vx * sn + s.vy * cs, vz = s.vx * cs - s.vy * sn; const pvx = vx + s.r * oz, pvz = vz - s.r * ox, vn = pvx * nx + pvz * nz; if (vn >= 0) return 0;
    const m = s.p.mass, I = s.p.Iz, rn = oz * nx - ox * nz, j = -(1 + e) * vn / (1 / m + rn * rn / I); let tx = -nz, tz = nx, vt = pvx * tx + pvz * tz; const rt = oz * tx - ox * tz, jt = clamp(-vt / (1 / m + rt * rt / I), -.28 * j, .28 * j);
    vx += (j * nx + jt * tx) / m; vz += (j * nz + jt * tz) / m; s.r += (j * rn + jt * rt) / I * .7; s.vx = vx * sn + vz * cs; s.vy = vx * cs - vz * sn; return -vn;
  };
  for (const [o, r] of HULL) {
    const ox = sn * o, oz = cs * o, x = s.x + ox, z = s.z + oz; let v = 0, nx = 0, nz = 0;
    const wall = (d, a, b) => { if (d > 0) { v = Math.max(v, solve(ox, oz, a, b, d)); nx = a; nz = b; } };
    wall(x + r - BX, -1, 0); wall(-BX - x + r, 1, 0); wall(z + r - BZ, 0, -1); wall(-BZ - z + r, 0, 1);
    const k = Math.floor(x / AV), j = Math.floor(z / ST);
    if (!isLot(k, j)) { const b = blockRect(k, j), x0 = b.x0 + WALK, x1 = b.x1 - WALK, z0 = b.z0 + WALK - 1, z1 = b.z1 - WALK + 1, px = clamp(x, x0, x1), pz = clamp(z, z0, z1), dx = x - px, dz = z - pz, d = Math.hypot(dx, dz); if (d < r) { if (d > 1e-4) wall(r - d, dx / d, dz / d); else { const q = [[x - x0, -1, 0], [x1 - x, 1, 0], [z - z0, 0, -1], [z1 - z, 0, 1]].sort((a, b2) => a[0] - b2[0])[0]; wall(q[0] + r, q[1], q[2]); } } }
    list ||= near(w, s.x, s.z); for (const p of list) { if (p.down) continue; const dx = x - p.x, dz = z - p.z, d = Math.hypot(dx, dz) || 1e-4; if (d > r + p.r) continue; if (p.kind === 'prop') { const vx = s.vx * sn + s.vy * cs, vz = s.vx * cs - s.vy * sn, sp = Math.hypot(vx, vz); p.down = true; const k2 = { cone: .003, barrel: .05, bin: .02, hydrant: .07, news: .04, bags: .02, sign: .02 }[p.t]; s.vx *= 1 - k2; s.vy *= 1 - k2; hits.push({ prop: p, v: sp, vx, vz, x: p.x, z: p.z }); } else { const q = solve(ox, oz, dx / d, dz / d, r + p.r - d); if (q > .3) hits.push({ v: q, x: p.x + dx / d * p.r, z: p.z + dz / d * p.r, nx: dx / d, nz: dz / d }); } }
    if (v > .3) hits.push({ v, x: x - nx * r, z: z - nz * r, nx, nz });
  }
  return hits;
}
/** Height of the ground: pavements are 14 cm up. */
export function groundY(x, z) { const k = Math.floor(x / AV), j = Math.floor(z / ST); if (isLot(k, j)) return 0; const b = blockRect(k, j), e = Math.min(x - b.x0, b.x1 - x, z - b.z0, b.z1 - z); return Math.abs(x) > BX + 8 ? 0 : clamp(e / .25, 0, 1) * .14; }

/** Scores and clocks while driving. */
export class Meter {
  constructor() { this.reset(); }
  reset() { Object.assign(this, { drift: 0, chain: 0, best: this.best || 0, hold: 0, run: null, t60: null, qm: null, top: 0, msg: null }); }
  step(dt, s) {
    this.msg = null; const v = s.vx, ang = v > 6 ? Math.abs(Math.atan2(s.vy, v)) : 0; this.angle = ang;
    if (ang > .21 && ang < 1.5) { this.chain += dt * ang * Math.hypot(s.vx, s.vy) * 20; this.hold = 1.1; } else if (this.chain > 0 && (this.hold -= dt) <= 0) this.bank();
    this.top = Math.max(this.top, v); if (s.speed < .4 && s.thr < .05) { this.run = null; this.armed = true; } if (this.armed && s.thr > .3 && v > .05) { this.run = { t: 0, d: s.dist }; this.armed = false; this.t60 = this.qm = null; }
    if (this.run) { const r = this.run; r.t += dt; if (this.t60 === null && v >= 26.822) { this.t60 = r.t; this.msg = ['0–60', r.t.toFixed(2) + ' s']; } if (this.qm === null && s.dist - r.d >= 402.336) { this.qm = r.t; this.msg = ['Quarter mile', r.t.toFixed(2) + ' s at ' + Math.round(v * 2.23694) + ' mph']; this.run = null; } if (r.t > 40) this.run = null; }
  }
  bank() { if (this.chain > 40) { const n = Math.round(this.chain); this.drift += n; this.msg = ['Drift', n.toLocaleString('en-US')]; if (n > this.best) this.best = n; } this.chain = 0; }
  crash() { this.lost = this.chain > 40; this.chain = 0; }
}
