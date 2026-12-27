// Bolt-on parts, built to measure. Each part follows the body surface, which is sampled once from the car's own mesh.
import * as THREE from 'three';
import { merge } from './glb.js';
const lerp = THREE.MathUtils.lerp, clamp = THREE.MathUtils.clamp, S = THREE.MathUtils.smoothstep;

/** Raster of the outermost surface seen along one axis. */
class Skin {
  constructor(geos, u, v, w, sign, u0, u1, v0, v1, d = .012) {
    this.a = [u0, v0, d]; this.nu = Math.ceil((u1 - u0) / d) + 1; this.nv = Math.ceil((v1 - v0) / d) + 1; const m = this.m = new Float32Array(this.nu * this.nv).fill(NaN);
    for (const g of geos) { const p = g.attributes.position.array, ix = g.index.array; for (let i = 0; i < ix.length; i += 3) {
      const A = ix[i] * 3, B = ix[i + 1] * 3, C = ix[i + 2] * 3, ax = (p[A + u] - u0) / d, ay = (p[A + v] - v0) / d, bx = (p[B + u] - u0) / d, by = (p[B + v] - v0) / d, cx = (p[C + u] - u0) / d, cy = (p[C + v] - v0) / d, den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy); if (Math.abs(den) < 1e-6) continue;
      for (let y = Math.max(0, Math.ceil(Math.min(ay, by, cy))); y <= Math.min(this.nv - 1, Math.max(ay, by, cy)); y++) for (let x = Math.max(0, Math.ceil(Math.min(ax, bx, cx))); x <= Math.min(this.nu - 1, Math.max(ax, bx, cx)); x++) {
        const s = ((by - cy) * (x - cx) + (cx - bx) * (y - cy)) / den, t = ((cy - ay) * (x - cx) + (ax - cx) * (y - cy)) / den; if (s < -.001 || t < -.001 || s + t > 1.001) continue; const z = s * p[A + w] + t * p[B + w] + (1 - s - t) * p[C + w], k = y * this.nu + x; if (Number.isNaN(m[k]) || z * sign > m[k] * sign) m[k] = z; } } }
  }
  at(u, v, miss = 0) { const [u0, v0, d] = this.a, x = clamp((u - u0) / d, 0, this.nu - 1.001), y = clamp((v - v0) / d, 0, this.nv - 1.001), i = x | 0, k = y | 0, f = x - i, g = y - k, M = (a, b) => this.m[b * this.nu + a]; const q = [M(i, k), M(i + 1, k), M(i, k + 1), M(i + 1, k + 1)], w = [(1 - f) * (1 - g), f * (1 - g), (1 - f) * g, f * g]; let s = 0, t = 0; for (let n = 0; n < 4; n++) if (!Number.isNaN(q[n])) { s += q[n] * w[n]; t += w[n]; } return t > .01 ? s / t : miss; }
}
/** Smooth curve through the outermost points of a bumper, so parts do not follow its vents. */
function fit(skin, sign) {
  const X = [], Y = []; for (let x = 0; x <= .74; x += .02) { let z = NaN; for (let y = .24; y <= .52; y += .02) for (const q of [x, -x]) { const v = skin.at(q, y, NaN); if (!Number.isNaN(v) && (Number.isNaN(z) || v * sign > z * sign)) z = v; } if (!Number.isNaN(z)) { X.push([1, x * x, x ** 6]); Y.push(z); } }
  const A = [0, 1, 2].map((i) => [0, 1, 2].map((j) => X.reduce((t, v) => t + v[i] * v[j], 0)).concat(X.reduce((t, v, n) => t + v[i] * Y[n], 0))); for (let i = 0; i < 3; i++) for (let j = 0; j < 3; j++) if (i !== j) { const k = A[j][i] / A[i][i]; for (let n = i; n < 4; n++) A[j][n] -= k * A[i][n]; } const c = A.map((q, i) => q[3] / q[i]); return (x) => c[0] + c[1] * x * x + c[2] * x ** 6;
}
export function makeSkins(geos) { const front = new Skin(geos, 0, 1, 2, 1, -.95, .95, .1, 1.3), back = new Skin(geos, 0, 1, 2, -1, -.95, .95, .1, 1.3); return { front, back, nose: fit(front, 1), tail: fit(back, -1), top: new Skin(geos, 0, 2, 1, 1, -.95, .95, -2.25, 2.3), side: new Skin(geos, 2, 1, 0, 1, -2.25, 2.3, .1, 1.3), }; }

// ---- small modelling kit
function finish(pos, idx) { const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setIndex(idx); const f = g.toNonIndexed(); f.computeVertexNormals(); f.setIndex([...Array(f.attributes.position.count).keys()]); return f; }
/** Joins closed rings of points into a solid with capped ends. smooth keeps shading soft along the length. */
function loft(rings, smooth = false, caps = true) {
  const n = rings[0].length, pos = [], idx = []; for (const r of rings) for (const p of r) pos.push(...p);
  for (let i = 0; i < rings.length - 1; i++) for (let k = 0; k < n; k++) { const a = i * n + k, b = i * n + (k + 1) % n, c = a + n, d = b + n; idx.push(a, b, c, b, d, c); }
  if (caps) { const m = rings.length - 1; for (let k = 1; k < n - 1; k++) { idx.push(0, k + 1, k); idx.push(m * n, m * n + k, m * n + k + 1); } }
  if (!smooth) return finish(pos, idx); const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setIndex(idx); g.computeVertexNormals(); return g;
}
const box = (w, h, d, x, y, z, rx = 0, ry = 0, rz = 0) => { const g = new THREE.BoxGeometry(w, h, d); g.deleteAttribute('uv'); g.setIndex(new THREE.BufferAttribute(new Uint32Array(g.index.array), 1)); g.applyMatrix4(new THREE.Matrix4().compose(new THREE.Vector3(x, y, z), new THREE.Quaternion().setFromEuler(new THREE.Euler(rx, ry, rz)), new THREE.Vector3(1, 1, 1))); return g; };
const flip = (g) => { const c = g.clone(), p = c.attributes.position.array, n = c.attributes.normal.array, i = c.index.array; for (let k = 0; k < p.length; k += 3) { p[k] *= -1; n[k] *= -1; } for (let k = 0; k < i.length; k += 3) [i[k], i[k + 1]] = [i[k + 1], i[k]]; return c; };
const both = (g) => [g, flip(g)];
/** Flat plate following a path: inner edge on the path, outer edge pushed out. path: [x, y, z, nx, nz, width] */
const plate = (path, t) => loft(path.map(([x, y, z, nx, nz, w, drop = 0]) => [[x - nx * .05, y, z - nz * .05], [x + nx * w, y - drop, z + nz * w], [x + nx * w, y - drop - t, z + nz * w], [x - nx * .05, y - t, z - nz * .05]]));
const tube = (r0, r1, len, seg = 20) => { const p = [[r0, 0], [r1, 0], [r1, len], [r0, len]]; return loft(p.concat([p[0]]).map(([r, z]) => Array.from({ length: seg }, (_, i) => [Math.cos(i / seg * 6.2832) * r, Math.sin(i / seg * 6.2832) * r, z])), false, false); };
const place = (g, x, y, z, ry = 0, rx = 0) => { g.applyMatrix4(new THREE.Matrix4().makeRotationFromEuler(new THREE.Euler(rx, ry, 0)).setPosition(x, y, z)); return g; };
// wing section, chord 1, leading edge at +z, upside down so that it pushes
const FOIL = [[.5, 0], [.42, .035], [.2, .052], [-.1, .045], [-.5, .012], [-.5, .002], [-.1, -.012], [.2, -.03], [.42, -.03]];

export const ARCH = [{ z: 1.30, y: .325 }, { z: -1.27, y: .325 }];
/** How far the body is pushed out over a wheel, and its slope. */
export function flare(y, z, w) {
  let g = 0, gy = 0, gz = 0; for (const a of ARCH) { const dy = y - a.y, dz = z - a.z, r = Math.hypot(dy, dz) || 1e-6; if (r > .68) continue; const top = 1 - S(y, .62, .84), low = S(y, .16, .34), k = (r < .39 ? 1 : 1 - S(r, .39, .68)) * top * low * w; if (k > g) { g = k; const e = .01, f = (yy, zz) => { const q = Math.hypot(yy - a.y, zz - a.z); return (q < .39 ? 1 : 1 - S(q, .39, .68)) * (1 - S(yy, .62, .84)) * S(yy, .16, .34) * w; }; gy = (f(y + e, z) - f(y - e, z)) / (2 * e); gz = (f(y, z + e) - f(y, z - e)) / (2 * e); } } return [g, gy, gz];
}

/** Returns geometry lists by material, tail pipe positions and which stock pieces to hide. */
export function buildParts(b, K) {
  const o = { paint: [], carbon: [], trim: [], grille: [], chrome: [], blower: [] }, s = b.s, P = b.parts, fo = s.frontOut, so = s.sideOut; const hide = new Set(); const out = { ...o };
  const fl = (y, z) => (P.fender === 'flare' ? flare(y, z, s.fenderW)[0] : P.fender === 'bolt' && ARCH.some((a) => Math.hypot(y - a.y, z - a.z) < .5) ? s.fenderW : 0);
  // --- path around the nose: from one front wheel, round the bumper, to the other. [x, y, z, nx, nz, width]
  const nose = (y, k, w) => {
    const p = [], side = (q) => { for (let i = 0; i <= 5; i++) { const t = q > 0 ? i / 5 : 1 - i / 5, z = lerp(1.70, 1.96, t); p.push([q * (Math.max(K.side.at(z, .30, .82), .79) + fl(y, z) * .6 * (1 - t)), z, lerp(.30, .85, t) * k]); } };
    side(1); for (let i = 0; i <= 16; i++) { const x = lerp(.76, -.76, i / 16); p.push([x, K.nose(x), 1]); } side(-1);
    return p.map(([x, z, q], i) => { const A = p[Math.max(0, i - 1)], B = p[Math.min(p.length - 1, i + 1)], dx = B[0] - A[0], dz = B[1] - A[1], l = Math.hypot(dx, dz) || 1; return [x, y, z, -dz / l, -dx / l, w * q]; }).map((q) => (q[4] < 0 && Math.abs(q[4]) > .5 ? [q[0], q[1], q[2], -q[3], -q[4], q[5]] : q));
  };
  const w = .03 + fo * .13;
  if (P.front === 'lip') o.carbon.push(plate(nose(.225, 1, w * .75), .022));
  if (P.front === 'drift') { o.paint.push(plate(nose(.25, 1.1, .035 + fo * .06), .07)); o.carbon.push(plate(nose(.178, 1, w * .8), .016)); for (const x of [.60, -.60]) { const z = K.nose(x), yaw = -Math.atan((K.nose(x + .05) - K.nose(x - .05)) / .1), c = Math.cos(yaw), q = Math.sin(yaw); o.grille.push(box(.23, .16, .05, x, .385, z - .012, 0, yaw)); for (const i of [-1.62, -.55, .55, 1.62]) o.paint.push(box(.014, .17, .035, x + i * .068 * c + q * .02, .385, z - i * .068 * q + c * .012, 0, yaw)); for (const j of [-1, 1]) o.paint.push(box(.24, .014, .035, x + q * .02, .385 + j * .083, z + c * .012, 0, yaw)); } o.chrome.push(place(tube(.022, .036, .012, 16), .42, .33, K.nose(.42) + .01)); }
  if (P.front === 'gt') {
    o.carbon.push(plate(nose(.185, 1.25, w * 1.35), .018)); o.paint.push(plate(nose(.225, 1, .02), .05));
    for (const [y, l] of [[.36, .26], [.50, .20]]) { const z0 = 1.76, q = []; for (let i = 0; i <= 4; i++) { const z = z0 + i / 4 * l, x = K.side.at(z, y, .8); q.push([x + fl(y, z) * .6, y + .05 - i / 4 * .055, z, 1, 0, .035 + fo * .07 * Math.sin((i + 1) / 5 * 2.4)]); } o.carbon.push(...both(plate(q, .008))); }
    for (const x of [.34, -.34]) { const z = K.nose(x); o.chrome.push(box(.007, .15, .007, x, .25, z + .02 + w * .5, .55)); }
  }
  if (P.front === 'maw' || P.front === 'gt') {
    const hw = P.front === 'maw' ? .46 + fo * .12 : .38, y0 = .245, y1 = P.front === 'maw' ? .47 : .40, n = 14, ring = (d, g) => Array.from({ length: n + 1 }, (_, i) => { const x = lerp(-hw - g, hw + g, i / n); return [x, K.nose(x) + d]; });
    const f = ring(.012, 0); o.grille.push(loft(f.map(([x, z]) => [[x, y0, z], [x, y1, z], [x, y1, z - .03], [x, y0, z - .03]])));
    for (let i = 0; i < 4; i++) { const y = lerp(y0 + .03, y1 - .03, i / 3); o.chrome.push(loft(ring(.016, -.03).map(([x, z]) => [[x, y - .004, z], [x, y + .004, z], [x, y + .004, z - .008], [x, y - .004, z - .008]]))); }
    for (const [y, h] of [[y1, .022], [y0 - .02, .02]]) o.paint.push(loft(ring(.02, .03).map(([x, z]) => [[x, y, z], [x, y + h, z], [x, y + h, z - .05], [x, y, z - .05]]))); for (const x of [hw + .015, -hw - .015]) o.paint.push(box(.03, y1 - y0 + .03, .05, x, (y0 + y1) / 2, K.nose(x) - .004)); hide.add('nose_strip');
  }
  // --- side skirts
  const zs = [.86, .7, .4, 0, -.4, -.7, -.84], sk = (y, W, d) => zs.map((z, i) => { const e = Math.min(1, Math.min(i, 6 - i) * .55 + .35), x = Math.max(.82, K.side.at(z, .24, .84)); return [x, y, z, 1, 0, W * e, d]; });
  if (P.skirt !== 'stock') hide.add('skirt');
  if (P.skirt === 'blade') o.carbon.push(...both(plate(sk(.175, .05 + so * .10), .014)));
  if (P.skirt === 'box') { const W = .035 + so * .07; o.paint.push(...both(loft(zs.map((z, i) => { const e = Math.min(1, Math.min(i, 6 - i) * .55 + .35), x = Math.max(.81, K.side.at(z, .3, .84)); return [[x - .06, .33, z], [x + .004, .33, z], [x + W * e, .25, z], [x + W * e * 1.1, .155, z], [x - .06, .145, z]]; })))); }
  if (P.skirt === 'wing') { const W = .06 + so * .11; o.carbon.push(...both(plate(sk(.17, W), .014))); const x = K.side.at(-.68, .24, .86); o.carbon.push(...both(box(.012, .17, .26, x + W * .9, .24, -.66, .25)), ...both(box(.010, .10, .20, x + W * .9, .21, .66, -.2))); }
  // --- hood
  const hy = (x, z) => K.top.at(x, z, .85), hk = s.hoodH;
  if (P.hood === 'vent') { hide.add('vent'); hide.add('vent_slat'); for (const sx of [1, -1]) for (let i = 0; i < 5; i++) { const z = 1.55 - i * .085, x = sx * (.30 + i * .012), y = hy(x, z), sl = (hy(x, z + .05) - hy(x, z - .05)) / .1; o.grille.push(box(.27, .006, .07, x, y + .003, z, -Math.atan(sl), sx * .12)); o.carbon.push(box(.27, .006, .072, x, y + .016 * hk, z - .012, -Math.atan(sl) - .22 * hk, sx * .12)); } }
  if (P.hood === 'cowl') { const r = [], n = 9; for (let i = 0; i < n; i++) { const t = i / (n - 1), z = lerp(1.62, .84, t), h = S(t, 0, .85) * .095 * hk, hw = lerp(.16, .30, t), row = []; for (const [a, k] of [[1.12, -.02], [1, .35], [.86, .92], [.5, 1.04], [0, 1.08], [-.5, 1.04], [-.86, .92], [-1, .35], [-1.12, -.02]]) { const x = a * hw; row.push([x, hy(x, z) + h * k + (k < 0 ? -.01 : .002), z]); } r.push(row); } o.hood = [loft(r, true)]; o.grille.push(box(.50, .07 * hk, .012, 0, hy(0, .84) + .045 * hk, .834)); }
  if (P.hood === 'scoop') { o.hood = []; for (const sx of [1, -1]) { const r = []; for (let i = 0; i <= 8; i++) { const t = i / 8, z = lerp(1.52, .98, t), h = .078 * hk * (1 - S(t, .25, 1)), W = .095 * (1 - t * .25), x0 = sx * .27; r.push([1.15, 1, .8, 0, -.8, -1, -1.15].map((a) => { const x = x0 + a * W; return [x, hy(x, z) + (Math.abs(a) > 1.1 ? -.008 : Math.abs(a) === 1 ? h * .55 : h) + .002, z]; })); } o.hood.push(loft(r, true, false)); o.grille.push(box(.17, .058 * hk, .02, sx * .27, hy(sx * .27, 1.5) + .030 * hk, 1.50)); } }
  if (P.hood === 'blower') { const y = hy(0, 1.3); o.grille.push(box(.40, .012, .56, 0, y + .004, 1.30, -.03)); const B = o.blower; B.push(box(.25, .10, .40, 0, y + .05, 1.30)); for (let i = 0; i < 9; i++) B.push(box(.262, .092, .010, 0, y + .052, 1.12 + i * .045)); B.push(box(.20, .05, .30, 0, y + .125, 1.30)); const h = .10 * hk + .05, top = y + .15; o.chrome.push(box(.27, h, .30, 0, top + h / 2, 1.32), box(.29, .012, .33, 0, top + h, 1.32)); for (const x of [-.08, 0, .08]) { o.grille.push(place(tube(0, .034, .012, 18), x, top + h * .55, 1.472)); o.chrome.push(box(.058, .006, .006, x, top + h * .55, 1.488, 0, 0, .5)); } o.trim.push(box(.02, .12, .30, .15, y + .02, 1.48, .3)); for (const sx of [1, -1]) o.chrome.push(place(tube(.05, .062, .016, 20), sx * .055, y + .03, 1.505)); }
  // --- bolt-on fenders with rivets
  if (P.fender === 'bolt') ARCH.forEach((a, k) => { const n = 22, r = [], fw = s.fenderW, a0 = k ? -.10 : -.12, a1 = Math.PI + .10; for (let i = 0; i <= n; i++) { const t = i / n, A = lerp(a0, a1, t), c = Math.cos(A), q = Math.sin(A), taper = Math.min(1, Math.min(t, 1 - t) * 6 + .35), pt = (R, dx) => { const y = a.y + q * R, z = a.z + c * R; return [clamp(K.side.at(z, clamp(y, .22, .80), .85), .80, .90) + dx, y, z]; }; const Ro = .485 - (k ? 0 : .01); r.push([pt(Ro, .001), pt(Ro - .012, .007), pt(.435, fw * .72 * taper + .012), pt(.392, fw * taper + .014), pt(.372, fw * taper), pt(.372, -.03), pt(Ro - .02, -.02)]); if (i % 3 === 1) o.chrome.push(...both((() => { const p = pt(Ro - .024, .014); return box(.008, .014, .014, ...p, A); })())); } o.paint.push(...both(loft(r, true))); });
  // --- rear
  const by = (x) => K.tail(x), fin = (x, z, y1, y0, d) => { const q = [[y0 + .06, z + d], [y1, z - .02], [y1 - .04, z - .045], [y0 + .035, z - .01], [y0, z + .06], [y0, z + d]]; return loft([-.004, .004].map((e) => q.map(([y, zz]) => [x + e, y, zz]))); };
  if (P.rear !== 'stock') hide.add('diffuser').add('diff_fin');
  if (P.rear === 'diff') { o.carbon.push(loft([-.62, -.3, 0, .3, .62].map((x) => [[x, .34, by(x, .34) + .02], [x, .33, by(x, .34) - .035], [x, .19, by(x, .34) + .16], [x, .175, by(x, .34) + .16]]))); for (let i = 0; i < 6; i++) { const x = lerp(-.48, .48, i / 5); o.carbon.push(fin(x, by(x) - .02, .33, .175, .20)); } }
  if (P.rear === 'race') { const z = -2.14; o.carbon.push(loft([-.74, -.72, -.3, 0, .3, .72, .74].map((x) => { const e = Math.abs(x) > .73 ? .5 : 1; return [[x, .335 * (e < 1 ? .95 : 1), z + .10], [x, .325, z - .055 * e], [x, .165, z + .50], [x, .152, z + .50]]; }))); for (let i = 0; i < 8; i++) { const x = lerp(-.70, .70, i / 7); o.carbon.push(fin(x, z - .035 * (Math.abs(x) > .65 ? 0 : 1), .325, .185, .40)); } o.trim.push(box(.05, .035, .03, 0, .30, z - .09)); }
  if (P.rear === 'cut') { o.grille.push(loft([-.66, -.35, 0, .35, .66].map((x) => [[x, .43, by(x, .40) - .012], [x, .43, by(x, .40) + .05], [x, .235, by(x, .32) + .05], [x, .235, by(x, .32) - .012]]))); for (const y of [.30, .385]) o.chrome.push(loft(Array.from({ length: 13 }, (_, i) => { const x = lerp(-.60, .60, i / 12), z = by(x, .36) - .03; return Array.from({ length: 10 }, (_, k) => [x, y + Math.cos(k * .6283) * .017, z + Math.sin(k * .6283) * .017]); }), true)); for (const x of [-.4, 0, .4]) o.chrome.push(box(.022, .10, .022, x, .343, by(x, .36) - .03)); }
  // --- wings. Angle turns the nose down
  const ty = K.top.at(0, -1.85, .92);
  if (P.wing !== 'none') hide.add(P.wing === 'duck' ? 'duck_lip' : '');
  const blade = (hw, chord, y, z, ang, curve = 0) => loft(Array.from({ length: 13 }, (_, i) => { const x = lerp(-hw, hw, i / 12), q = Math.abs(x) / hw, cs = Math.cos(ang), sn = Math.sin(ang); return FOIL.map(([u, v]) => { const Z = u * chord, Y = v * chord * -1.0; return [x, y + Y * cs - Z * sn - curve * q * q, z + Z * cs + Y * sn]; }); }), false);
  const ang = s.wingA * Math.PI / 180, hw = .84 * s.wingW, H = ty + .05 + s.wingH;
  if (P.wing === 'duck') o.paint.push(loft(Array.from({ length: 15 }, (_, i) => { const x = lerp(-.76, .76, i / 14), q = 1 - (Math.abs(x) / .80) ** 6, z = -2.0, y = K.top.at(x, -1.88, .9), h = (.03 + s.wingH * .32) * (.35 + .65 * q); return [[x, y - .004, -1.80], [x, y + h * .35, -1.92], [x, y + h, z - .10], [x, y + h - .012, z - .106], [x, y - .03, z - .06], [x, y - .03, z]]; }), false));
  if (P.wing === 'street') { o.paint.push(blade(hw * .92, .23, H, -1.98, ang, .02)); for (const x of [.42, -.42]) o.trim.push(loft([[ty - .01, .10], [H - .012, .075]].map(([y, d]) => [[x - .012, y, -1.90 + d / 2], [x + .012, y, -1.90 + d / 2], [x + .012, y, -1.96 - d / 2], [x - .012, y, -1.96 - d / 2]]))); }
  if (P.wing === 'gt' || P.wing === 'deck') { o.carbon.push(blade(hw, .30, H + .05, -2.02, ang, .03)); if (P.wing === 'deck') o.carbon.push(blade(hw, .20, H + .20, -2.10, ang * 1.4 + .1, .03)); for (const x of [hw, -hw]) o.paint.push(box(.010, P.wing === 'deck' ? .34 : .20, .36, x, H + (P.wing === 'deck' ? .10 : .02), -2.04)); for (const x of [.36, -.36]) o.trim.push(loft([[ty - .01, .22, -1.86], [H + .03, .10, -2.0]].map(([y, d, z]) => [[x - .006, y, z + d / 2], [x + .006, y, z + d / 2], [x + .006, y, z - d / 2], [x - .006, y, z - d / 2]]))); }
  if (P.wing === 'swan') { o.carbon.push(blade(hw, .31, H + .05, -2.06, ang, .035)); for (const x of [hw, -hw]) o.paint.push(box(.010, .24, .38, x, H, -2.08)); for (const x of [.34, -.34]) { const r = [], A = [[ty - .01, -1.74, .16], [H - .02, -1.78, .09], [H + .10, -1.88, .075], [H + .125, -2.0, .06], [H + .055, -2.08, .05]]; for (const [y, z, d] of A) r.push([[x - .006, y, z + d / 2], [x + .006, y, z + d / 2], [x + .006, y - d * .2, z - d / 2], [x - .006, y - d * .2, z - d / 2]]); o.trim.push(loft(r)); } }
  // --- roof
  const ry = (x, z) => K.top.at(x, z, 1.27);
  if (P.roof === 'scoop') { const r = []; for (let i = 0; i <= 8; i++) { const t = i / 8, z = lerp(.02, -.52, t), h = .085 * (1 - S(t, .2, 1)), W = .17 * (1 - t * .35); r.push([1.15, 1, .75, 0, -.75, -1, -1.15].map((a) => [a * W, ry(a * W, z) + (Math.abs(a) > 1.1 ? -.008 : Math.abs(a) === 1 ? h * .5 : h) + .002, z])); } o.roof = [loft(r, true, false)]; o.grille.push(box(.30, .06, .02, 0, ry(0, 0) + .035, 0)); }
  if (P.roof === 'vortex') for (let i = 0; i < 9; i++) { const x = lerp(-.44, .44, i / 8), z = -.80 + Math.abs(x) * .12; o.carbon.push(loft([[-.004, .004], [.004, .004]].map(([a]) => [[x + a, ry(x, z) - .01, z + .07], [x + a, ry(x, z) + .012, z + .02], [x + a, ry(x, z) + .062, z - .065], [x + a, ry(x, z - .07) - .01, z - .07]]))); }
  if (P.roof === 'shark') o.trim.push(loft([[.014, .10], [.010, .07], [.002, .01]].map(([a, d], i) => { const y = ry(0, -.66) - .006 + i * .034, z = -.62 - i * .035; return [[a, y, z + d * .6], [a, y, z - d], [-a, y, z - d], [-a, y, z + d * .6]]; })));
  if (P.roof !== 'stock') hide.add('antenna');
  // --- exhaust
  const tips = [], pipe = (x, y, z, r, len, ry_ = Math.PI) => { o.chrome.push(place(tube(r * .86, r, len), x, y, z, ry_)); o.grille.push(place(tube(0, r * .86, .01), x + Math.sin(ry_) * (len - .05), y, z + Math.cos(ry_) * (len - .05), ry_)); tips.push({ x: x + Math.sin(ry_) * len, y, z: z + Math.cos(ry_) * len, side: Math.sin(ry_) }); };
  if (P.exhaust === 'stock') tips.push({ x: .47, y: .3, z: -2.24, side: 0 }, { x: -.47, y: .3, z: -2.24, side: 0 }); else hide.add('exhaust_tip');
  if (P.exhaust === 'quad') for (const x of [.52, .40, -.40, -.52]) pipe(x, .30, -2.06, .042, .15); if (P.exhaust === 'cannon') pipe(-.46, .295, -1.98, .070, .27); if (P.exhaust === 'center') for (const x of [.07, -.07]) pipe(x, .31, -2.06, .052, .16);
  if (P.exhaust === 'side') for (const sx of [1, -1]) for (const z of [-.60, -.72]) pipe(sx * .80, .17, z, .036, .12 + (P.skirt === 'stock' ? 0 : .06 + so * .06), sx * 1.95);
  Object.assign(out, o); return { geo: out, tips, hide };
}
