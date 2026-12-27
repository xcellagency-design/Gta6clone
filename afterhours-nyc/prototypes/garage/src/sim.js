// Driving physics, engine and dyno. Pure: no rendering, runs in Node. SI units.
// Frame: x forward, y left, yaw counter-clockwise from above. World heading h: forward = (sin h, cos h).
import { ENGINES, INDUCTION, wheelR } from './build.js';

const clamp = (v, a, b) => (v < a ? a : v > b ? b : v), lerp = (a, b, t) => a + (b - a) * t;
const RPM = 60 / (2 * Math.PI), G = 9.81;
export const WB = 2.57;
export function curve(pts, x) { if (x <= pts[0][0]) return pts[0][1]; for (let i = 1; i < pts.length; i++) if (x < pts[i][0]) { const [a, p] = pts[i - 1], [b, q] = pts[i]; return p + (q - p) * (x - a) / (b - a); } return pts[pts.length - 1][1]; }

/** Everything the physics needs, worked out from the player's choices. */
export function specOf(b) {
  const e = ENGINES[b.engine], ind = INDUCTION[b.ind], t = b.t, s = b.s;
  const rimKg = 4 * (s.rim - 17) * 1.1 + 4 * (s.rimW - .22) * 30, wing = { none: 0, duck: .25, street: .55, gt: 1, swan: 1.1, deck: 1.25 }[b.parts.wing], ang = wing > .3 ? .35 + s.wingA / 14 : 1;
  const kit = { stock: 0, lip: .3, gt: 1, maw: .15, drift: .3 }[b.parts.front] * (.5 + s.frontOut);
  const mass = 1340 + e.kg + ind.kg - [0, 45, 130, 235][t.weight] + rimKg + [0, 6, 12, 24][t.nitrous] + (b.drive === 'awd' ? 58 : 0) + (wing > .3 ? 7 : 0) + (b.parts.fender === 'bolt' ? 9 : 0) - (b.drive === 'fwd' ? 18 : 0);
  const lower = -(s.rideF + s.rideR) / 2, width = s.rimW - .22, wide = (s.outF + s.outR) / 2;
  const cam = (c) => 1 + (c < 3 ? c * .012 : .036 - (c - 3) * .021), mu0 = [1.02, 1.14, 1.27, 1.42][t.tires];
  // grip front to rear follows the springs, the drift slider and how far the car sits from the road
  const slam = lower > .085 ? (lower - .085) * 2.2 : 0, stiff = s.spring > 1.7 ? (s.spring - 1.7) * .05 : 0, thin = s.tyre < .15 ? (.15 - s.tyre) * .15 : 0;
  const mu = mu0 * (1 + width * .55 + lower * .35 + wide * .25 - slam - stiff - thin + [0, .012, .03, .045][t.suspension]);
  const frontKg = .53 + (e.kg + ind.kg) / mass * .42;
  return {
    e, ind, mass, Iz: mass * 1.62, hcg: .48 - lower * .7, frontKg, a: WB * (1 - frontKg), b: WB * frontKg,
    muF: mu * cam(s.camF) * (1 - s.springBal * .16 + s.drift * .06), muR: mu * cam(s.camR) * 1.035 * (1 + s.springBal * .16 - s.drift * .24),
    peakX: .11, peakY: lerp(.135, .105, t.tires / 3), fall: lerp(.90, .84, t.tires / 3) + s.drift * .06,
    R: wheelR(s), Iw: 2.1 + (s.rim - 17) * .12, Ie: .15 + Math.max(0, e.kg) * .0008 - t.engine * .015,
    nm: e.nm * [1, 1.07, 1.17, 1.27][t.engine], red: e.red + [0, 100, 300, 600][t.engine], idle: e.idle,
    boost: ind.max * s.boost, safe: e.safe * [1, 1.12, 1.35, 1.9][t.engine], hot: 0,
    gears: [s.g1, s.g2, s.g3, s.g4, s.g5, s.g6], final: s.final, rev: 3.3, eff: b.drive === 'awd' ? .84 : .88, shift: [.28, .17, .13, .05][t.gearbox],
    split: { rwd: 0, awd: .4, fwd: 1 }[b.drive], diff: s.diff, drift: s.drift,
    brake: [13200, 16000, 20000, 25000][t.brakes], bias: s.brakeBias, lock: s.lock * Math.PI / 180,
    cda: .66 + wing * .045 * (.6 + ang * .7) * s.wingW + kit * .012 + (b.parts.fender === 'stock' ? 0 : s.fenderW * .55) - lower * .35, clF: .02 + kit * .28 + lower * .5, clR: .04 + wing * .62 * ang * s.wingW * (.75 + s.wingH) + lower * .4 + { stock: 0, diff: .06, race: .22, cut: 0 }[b.parts.rear],
    nosKg: [0, 3, 6, 11][t.nitrous], shot: s.shot, spring: s.spring * [1, 1.25, 1.5, 1.8][t.suspension],
  };
}
/** Naturally aspirated torque at the crank, before friction of a blower. */
const na = (p, rpm) => { const k = rpm * p.e.red / p.red; return p.nm * curve(p.e.curve, k); };
export function boostAt(p, rpm) { const i = p.ind; if (!i.max) return 0; const k = clamp((rpm - i.lo) / (i.hi - i.lo), 0, 1), hi = rpm / p.red; return p.boost * k * k * (3 - 2 * k) * (1 - i.choke * Math.max(0, hi - .55) / .45 * 1.6); }
/** Crank torque with a given boost. Past the engine's safe boost each extra bar brings less. */
export function torque(p, rpm, bar) { const over = Math.max(0, bar - p.safe), good = bar - over * .55; const d = p.ind.drag ? p.nm * p.ind.drag * (1 + rpm / p.red) * (p.boost / p.ind.max + .3) : 0; return na(p, rpm) * (1 + good * .74) - d; }

/** Steady full-throttle pull, as the dyno draws it. */
export function dyno(p) {
  const pts = []; let hp = 0, nm = 0, hpAt = 0, nmAt = 0;
  for (let r = 1000; r <= p.red; r += 100) { const bar = boostAt(p, r), q = torque(p, r, bar), h = q * r / 7127; pts.push([r, q, h, bar]); if (h > hp) { hp = h; hpAt = r; } if (q > nm) { nm = q; nmAt = r; } }
  return { pts, hp, nm, hpAt, nmAt };
}

export class Sim {
  constructor(p) { this.p = p; this.reset(0, 0, 0); }
  reset(x, z, h) {
    Object.assign(this, { x, z, h, vx: 0, vy: 0, r: 0, wf: 0, wr: 0, rpm: this.p.idle, gear: 1, shiftT: 0, boost: 0, heat: .15, nos: this.p.nosKg, nosOn: false, steer: 0, ax: 0, ay: 0, slipF: 0, slipR: 0, spinR: 0, spinF: 0, cut: 0, blow: 0, pop: 0, dist: 0, limp: false, thr: 0, mu: 1, dive: 0, diveV: 0, roll: 0, rollV: 0 });
  }
  get speed() { return Math.hypot(this.vx, this.vy); }
  /** in: throttle, brake 0..1, steer -1..1 (right positive), hand, nos, auto (default true), tc 0..1 */
  step(dt, i) {
    const p = this.p, v = this.vx, av = Math.abs(v), W = p.mass * G;
    // --- steering: full lock when slow, about the tyre's best angle when fast, more when catching a slide
    const slide = av > 4 ? Math.atan2(this.vy, av) : 0;
    const thr0 = i.throttle, best = Math.atan(WB * p.muF * G * 1.02 / Math.max(v * v, 20)) + p.peakY * lerp(.70, .98, Math.max(p.drift, i.hand ? 1 : 0)), max = Math.min(p.lock, best);
    // the wheel is held relative to where the car is really going, so the front keeps gripping in a slide. The steering lock is the limit
    const want = clamp(-i.steer * max + (av > 5 && v > 0 ? slide * (i.hand ? .3 : .92) * clamp((av - 5) / 4, 0, 1) : 0), -p.lock, p.lock);
    this.steer += clamp(want - this.steer, -dt * 5.5, dt * 5.5);
    // --- engine, clutch and gearbox
    let ratio = (this.gear > 0 ? p.gears[this.gear - 1] : this.gear < 0 ? -p.rev : 0) * p.final, driven = p.split === 1 ? this.wf : p.split === 0 ? this.wr : this.wr * .6 + this.wf * .4;
    let thr = i.throttle, brk = i.brake;
    if (this.gear < 0) { thr = i.brake; brk = i.throttle; }
    if (i.auto !== false) { if (this.gear > 0 && i.brake > .3 && i.throttle < .1 && v < .6) { this.gear = -1; } else if (this.gear < 0 && i.throttle > .1 && v > -.8) { this.gear = 1; } }
    if (i.hold) { thr = 0; brk = 1; }
    const wheelRpm = Math.abs(driven * ratio) * RPM; this.cut = Math.max(0, this.cut - dt); this.shiftT = Math.max(0, this.shiftT - dt);
    const launch = lerp(p.idle, Math.min(p.red * .62, curveMax(p)), thr), locked = wheelRpm > launch * .96 || (thr < .05 && wheelRpm > p.idle);
    const target = this.shiftT > 0 ? Math.max(p.idle, wheelRpm) : locked ? wheelRpm : Math.max(launch, wheelRpm);
    this.rpm += (target - this.rpm) * Math.min(1, dt * (locked && !this.shiftT ? 60 : 14));
    if (this.rpm > p.red + 60) { this.cut = .045; if (thr > .8) this.pop = Math.max(this.pop, .35); }
    if (i.auto !== false && this.gear > 0 && !this.shiftT) {
      const up = p.red * lerp(.62, .975, thr), next = p.gears[this.gear] / p.gears[this.gear - 1], gripR = this.spinR < 2.2 || av > 25;
      if (this.gear < 6 && this.rpm > up && gripR) this.shiftTo(this.gear + 1);
      else if (this.gear > 1) { const down = wheelRpm * p.gears[this.gear - 2] / p.gears[this.gear - 1]; if (this.spinR < 1.2 && this.spinF < 1.2 && down < p.red * lerp(.42, .80, thr) * (brk > .2 ? 1.15 : 1)) this.shiftTo(this.gear - 1); }
    }
    const powered = this.cut <= 0 && this.shiftT <= 0 ? thr : 0; this.thr = powered;
    const wantBar = boostAt(p, this.rpm) * (powered > .15 ? powered : 0), lag = p.ind.max ? (wantBar > this.boost ? p.ind.lag * lerp(1.5, .8, clamp(this.rpm / p.red, 0, 1)) : .12) : 1;
    if (p.ind.turbo && this.boost > .35 && powered < .15 && this.blow <= 0) this.blow = clamp(this.boost / 1.5, .3, 1);   // valve opens once per lift
    if (powered > .4) this.blow = 0;
    this.boost += (wantBar - this.boost) * Math.min(1, dt / lag * 1.6);
    if (powered < .1 && this.rpm > p.red * .62 && this.thrWas > .6) this.pop = 1; this.thrWas = powered; this.pop = Math.max(0, this.pop - dt * 1.6);
    let Te = torque(p, this.rpm, this.boost) * powered - (1 - powered) * (18 + p.nm * .05 + this.rpm * .006) * (this.rpm > p.idle * 1.05 ? 1 : 0);
    this.nosOn = !!i.nos && this.nos > 0 && powered > .5 && this.gear > 0 && this.rpm > 1800;
    if (this.nosOn) { Te += Math.min(p.shot * 7127 / this.rpm, p.shot * 2.6); this.nos = Math.max(0, this.nos - dt * p.shot / 100 * .62); }
    const power = Math.max(0, Te * this.rpm / 7127); this.power = power;
    const over = Math.max(0, this.boost - p.safe); this.heat = clamp(this.heat + dt * (power / 700 * .035 + over * .11 + (this.nosOn ? p.shot / 300 * .06 : 0) - (this.heat - .1) * (.03 + av * .0011)), 0, 1.15);
    if (this.heat > 1) this.limp = true; else if (this.heat < .72) this.limp = false; if (this.limp) Te *= .55;
    let Td = this.shiftT > 0 ? 0 : Te * ratio * p.eff;
    // --- loads
    const q = .5 * 1.2 * v * v, dF = q * p.clF, dR = q * p.clR, shiftLoad = clamp(p.mass * this.ax * p.hcg / WB, -W * .42, W * .42);
    const Ff = Math.max(200, W * p.frontKg - shiftLoad + dF), Fr = Math.max(200, W * (1 - p.frontKg) + shiftLoad + dR);
    // --- traction help: eases the engine back when the tyres are far past their best. The player can turn it off.
    const tc = i.tc ?? .5; if (tc > 0 && this.gear > 0 && Td > 0) { const lim = Math.min(p.split ? p.muF * Ff / p.split : 1e9, p.split < 1 ? p.muR * Fr / (1 - p.split) : 1e9) * p.R * this.mu, sp = Math.max(this.spinR * (p.split < 1 ? 1 : 0), this.spinF * (p.split > 0 ? 1 : 0)); Td = lerp(Td, Math.min(Td, lim * (.96 - .5 * clamp(sp - 1, 0, 1))), tc); }
    const Ieng = this.shiftT > 0 || !locked ? 0 : p.Ie * ratio * ratio, brakeN = brk * p.brake, muk = this.mu;
    const f = this.axle('wf', dt, Td * p.split, Ieng * p.split, brakeN * p.bias, Ff, p.muF * muk, v, this.vy + p.a * this.r, this.steer, false);
    const r = this.axle('wr', dt, Td * (1 - p.split), Ieng * (1 - p.split), brakeN * (1 - p.bias) + (i.hand ? 14000 : 0), Fr, p.muR * muk * (i.hand ? .82 : 1), v, this.vy - p.b * this.r, 0, !!i.hand);
    if (p.split > 0 && p.split < 1) { const m = (this.wf + this.wr) / 2, k = Math.min(1, dt * 14); this.wf += (m - this.wf) * k * .5; this.wr += (m - this.wr) * k * .5; }
    this.slipF = f.k; this.slipR = r.k; this.spinF = Math.abs(f.kx); this.spinR = Math.abs(r.kx);
    const cs = Math.cos(this.steer), sn = Math.sin(this.steer), Fxf = f.x * cs - f.y * sn, Fyf = f.x * sn + f.y * cs;
    const roll = W * .013 * clamp(v, -1, 1), drag = .5 * 1.2 * p.cda * v * av + roll;
    const ax = (Fxf + r.x - drag) / p.mass, ay = (Fyf + r.y) / p.mass - .5 * 1.2 * 1.1 * this.vy * Math.abs(this.vy) / p.mass;
    let rz = (p.a * Fyf - p.b * r.y) / p.Iz; rz -= this.r * (.55 + p.diff * .35) * clamp(av / 8, 0, 1);   // tyres and differential resist turning on the spot
    // stability help: a wall at a wide angle so a slide does not become a spin, and a gentle pull straight when the driver lets go
    if (av > 5 && v > 0) { const lim = lerp(.55, .85, p.drift), o = Math.abs(slide) - lim; if (o > 0) rz += Math.sign(slide) * o * 26 - (this.r * slide < 0 ? this.r * o * 12 : 0); const idle = 1 - Math.max(Math.abs(i.steer), i.hand ? 1 : 0, thr0 * p.drift); if (idle > 0) rz += slide * 5 * idle; }
    this.vx += dt * (ax + this.r * this.vy); this.vy += dt * (ay - this.r * v); this.r += dt * rz;
    if (av < 1.2 && !thr) { this.vy *= 1 - Math.min(1, dt * 10); this.r *= 1 - Math.min(1, dt * 10); if (brk > .05 || i.hold) this.vx *= 1 - Math.min(1, dt * 12); }
    if (av < 4) { const k = 1 - av / 4; this.vy += (0 - this.vy) * k * Math.min(1, dt * 8); this.r += (v * Math.tan(this.steer) / WB - this.r) * k * Math.min(1, dt * 12); }
    this.r = clamp(this.r, -3.2, 3.2);
    this.h += this.r * dt; const s = Math.sin(this.h), c = Math.cos(this.h); this.x += dt * (this.vx * s + this.vy * c); this.z += dt * (this.vx * c - this.vy * s); this.dist += Math.abs(this.vx) * dt;
    this.ax += (ax - this.ax) * Math.min(1, dt * 14); this.ay += (ay - this.ay) * Math.min(1, dt * 14);
    // --- body movement on its springs, for the picture and the camera
    const w2 = 62 * p.spring, dm = 9.5 * Math.sqrt(p.spring); this.diveV += dt * (-w2 * this.dive - dm * this.diveV + this.ax * .27); this.dive += this.diveV * dt; this.rollV += dt * (-w2 * this.roll - dm * this.rollV + this.ay * .40); this.roll += this.rollV * dt;
  }
  shiftTo(g) { if (g === this.gear || g < -1 || g > 6 || g === 0) return; if (g < this.gear && g > 0 && Math.abs(this.wr) * p_(this, g) * RPM > this.p.red * 1.08) return; if (g > this.gear && this.thr > .7) this.pop = Math.max(this.pop, .6); this.gear = g; this.shiftT = this.p.shift; }
  axle(k, dt, Td, Ie, Fb, Fz, mu, vx, vy, steer, hand) {
    const p = this.p, R = p.R, c = Math.cos(steer), s = Math.sin(steer), vl = vx * c + vy * s, vt = -vx * s + vy * c, ref = Math.max(Math.abs(vl), 2.5), I = p.Iw + Ie;
    const w0 = this[k]; let w = w0; if (!hand) Fb = Math.min(Fb, mu * Fz * .93);   // anti-lock
    const kx = (w * R - vl) / ref / p.peakX, ky = vt / Math.max(Math.abs(vl), 2.5) / p.peakY, kk = Math.hypot(kx, ky) || 1e-6;
    const m = kk < 1 ? kk * (1.5 - .5 * kk * kk) : lerp(p.fall, 1, Math.exp(-(kk - 1) * .55)), F = mu * Fz * (1 - .000009 * Math.max(0, Fz - 7000)) * m, Fx = F * kx / kk, Fy = -F * ky / kk;
    // wheel speed is solved implicitly: tyres are far too stiff for a plain step
    const dF = F / kk / ref / p.peakX * R, tb = Fb * R; let dw = dt * (Td - Fx * R) / (I + dt * dF * R); w += dw;
    if (tb > 0) { const mb = dt * tb / (I + dt * dF * R); w = Math.abs(w) <= mb ? 0 : w - Math.sign(w) * mb; }
    this[k] = clamp(w, -120, 420); 
    // a wheel without brakes passes on exactly the torque it does not keep for itself
    const X = tb > 0 ? Fx : clamp((Td - I * (w - w0) / dt) / R, -mu * Fz, mu * Fz); return { x: kk < .02 && !Td ? 0 : X, y: Fy, k: kk, kx };
  }
}
const p_ = (s, g) => s.p.gears[g - 1] * s.p.final;
const curveMax = (p) => { if (!p._pk) { let m = 0; for (let r = 1500; r < p.red; r += 100) { const q = torque(p, r, boostAt(p, r)); if (q > m) { m = q; p._pk = r; } } } return p._pk; };

/** Runs the same physics as the road on an endless straight. No separate formula, so the card never lies. */
export function measure(p) {
  const s = new Sim(p), d = dyno(p), o = { hp: d.hp, nm: d.nm, hpAt: d.hpAt, nmAt: d.nmAt, pts: d.pts, kg: p.mass, t60: null, t100: null, qm: null, qmV: null, top: 0 }; let t = 0, best = 0, flat = 0; const dt = 1 / 120;
  while (t < 110) { s.step(dt, { throttle: 1, brake: 0, steer: 0, tc: 1 }); s.heat = Math.min(s.heat, .6); t += dt; if (o.t60 === null && s.vx >= 26.822) o.t60 = t; if (o.t100 === null && s.vx >= 44.704) o.t100 = t; if (o.qm === null && s.dist >= 402.336) { o.qm = t; o.qmV = s.vx; } if (s.vx > best + .002) { best = s.vx; flat = 0; } else if ((flat += dt) > 4) break; }
  o.top = best; const b = new Sim(p); b.vx = 26.822; b.wf = b.wr = b.vx / p.R; b.gear = 3; let u = 0; while (b.vx > .7 && u < 12) { b.step(dt, { throttle: 0, brake: 1, steer: 0 }); u += dt; } o.stop = b.dist; return o;
}
