// The car: turns a build into meshes. Body panels come from the game's own Vesper model.
import * as THREE from 'three';
import vesper from '../../../assets/vehicles/vesper.glb'; import split5 from '../../../assets/vehicles/wheel_split5.glb'; import mesh8 from '../../../assets/vehicles/wheel_mesh8.glb'; import solid6 from '../../../assets/vehicles/wheel_solid6.glb';
import y7 from '../../../assets/vehicles/wheel_v10_y7.glb'; import mesh10 from '../../../assets/vehicles/wheel_v10_mesh10.glb'; import solid5 from '../../../assets/vehicles/wheel_v10_solid5.glb'; import brakeGlb from '../../../assets/vehicles/brake.glb';
import { readGlb, merge, byMaterial } from './glb.js'; import { carMaterials, paintMaterial, setPaint, uLiv } from './materials.js'; import { Livery } from './livery.js'; import { buildParts, makeSkins, flare } from './parts.js'; import { wheelR, ZONES } from './build.js';

const WHEEL = { split5, mesh8, solid6, v10_y7: y7, v10_mesh10: mesh10, v10_solid5: solid5 };
const ZONE = { hood: 'hood', roof: 'roof', trunk: 'trunk', mirror: 'mirrors', front_bumper: 'kit', rear_bumper: 'kit', bumper_bar: 'kit', nose_bar: 'kit', duck_lip: 'kit' };
export const TRACK = .76, AXLE = [1.30, -1.27];
const lathe = (pts, seg = 48) => { const g = new THREE.LatheGeometry(pts.map(([r, x]) => new THREE.Vector2(r, x)), seg); g.rotateZ(-Math.PI / 2); g.deleteAttribute('uv'); return g; };

export class Car {
  constructor(o = {}) {
    this.root = new THREE.Group(); this.body = new THREE.Group(); this.root.add(this.body); this.mat = carMaterials(); this.mat.carbon = paintMaterial(false); setPaint(this.mat.carbon, { f: 'carbon', c: '#141618', d: '#2a2d30' });
    this.livery = new Livery(o.liveryScale || 1); uLiv.value = this.livery.tex; this.paint = {}; for (const z in ZONES) this.paint[z] = paintMaterial(); this.rimMat = paintMaterial(false); this.capMat = this.mat.chrome;
    this.raw = readGlb(vesper); const P = this.raw.filter((p) => p.mat === 'paint'); this.skins = makeSkins(P.filter((p) => !['mirror', 'duck_lip'].includes(p.node)).map((p) => p.geo));
    this.panels = {}; for (const p of P) { const z = ZONE[p.node] || 'body', key = p.node === 'duck_lip' ? 'duck_lip' : z; (this.panels[key] ||= []).push(p.geo); }
    this.shell = {}; for (const k in this.panels) { const g = merge(this.panels[k]), m = new THREE.Mesh(g, this.paint[k === 'duck_lip' ? 'kit' : k]); m.castShadow = true; m.userData.paint = true; g.userData = { p: g.attributes.position.array.slice(), n: g.attributes.normal.array.slice() }; this.shell[k] = m; this.body.add(m); }
    // fixed trim in one mesh per material; pieces a kit can hide stay separate
    const loose = new Set(['exhaust_tip', 'diffuser', 'diff_fin', 'skirt', 'antenna', 'nose_strip', 'vent', 'vent_slat']); this.loose = {}; const rest = [];
    for (const p of this.raw) { if (p.mat === 'paint') continue; if (loose.has(p.node)) (this.loose[p.node] ||= []).push(p); else if (p.mat === 'trim' && p.node === 'body') (this.trimBody ||= []).push(p.geo); else rest.push(p); }
    const add = (g, mat, o2 = {}) => { const m = new THREE.Mesh(g, mat); Object.assign(m, o2); this.body.add(m); return m; };
    for (const [mat, g] of byMaterial(rest)) { const m = add(g, this.mat[mat] || this.mat.trim); if (mat === 'glass') { m.renderOrder = 3; this.glass = m; } if (mat === 'lens_clear') m.renderOrder = 4; if (['under', 'trim', 'interior'].includes(mat)) m.castShadow = true; }
    { const g = merge(this.trimBody); g.userData = { p: g.attributes.position.array.slice(), n: g.attributes.normal.array.slice() }; this.arch = add(g, this.mat.trim); }
    for (const k in this.loose) this.loose[k] = this.loose[k].length ? [...byMaterial(this.loose[k])].map(([mat, g]) => add(g, this.mat[mat])) : [];
    this.kit = {}; for (const [k, m] of Object.entries({ paint: this.paint.kit, hood: this.paint.hood, roof: this.paint.roof, carbon: this.mat.carbon, trim: this.mat.trim, grille: this.mat.grille, chrome: this.mat.chrome, blower: new THREE.MeshStandardMaterial({ color: '#9a9da1', roughness: .3, metalness: 1 }) })) { this.kit[k] = add(new THREE.BufferGeometry(), m, { castShadow: true, visible: false }); this.kit[k].userData.paint = ['paint', 'hood', 'roof'].includes(k); }
    // plates
    this.plateCv = document.createElement('canvas'); this.plateCv.width = 256; this.plateCv.height = 128; this.plateTex = new THREE.CanvasTexture(this.plateCv); this.plateTex.colorSpace = THREE.SRGBColorSpace;
    const pl = add(new THREE.PlaneGeometry(.30, .15), new THREE.MeshStandardMaterial({ map: this.plateTex, roughness: .45 })); pl.position.set(0, .56, -2.158); pl.rotation.y = Math.PI;
    // wheels
    this.wheelSrc = {}; const br = readGlb(brakeGlb); this.brakeGeo = { disc: merge(br.filter((p) => p.mat === 'disc').map((p) => p.geo)), caliper: merge(br.filter((p) => p.mat === 'caliper').map((p) => p.geo)) };
    this.wheels = [0, 1, 2, 3].map((i) => {
      const left = i % 2 === 0, w = { front: i < 2, side: left ? 1 : -1, hub: new THREE.Group(), steer: new THREE.Group(), camber: new THREE.Group(), spin: new THREE.Group(), face: new THREE.Group() }; this.root.add(w.hub); w.hub.add(w.steer); w.steer.add(w.camber); w.camber.add(w.spin); w.spin.add(w.face); if (!left) w.face.rotation.y = Math.PI;
      w.tire = new THREE.Mesh(new THREE.BufferGeometry(), this.mat.rubber); w.rim = new THREE.Mesh(new THREE.BufferGeometry(), this.rimMat); w.barrel = new THREE.Mesh(new THREE.BufferGeometry(), this.rimMat); w.lip = new THREE.Mesh(new THREE.BufferGeometry(), this.mat.chrome); w.nuts = new THREE.Mesh(new THREE.BufferGeometry(), this.mat.chrome); w.disc = new THREE.Mesh(this.brakeGeo.disc, this.mat.disc); w.cal = new THREE.Mesh(this.brakeGeo.caliper, this.mat.caliper);
      w.tire.castShadow = w.rim.castShadow = true; w.face.add(w.tire, w.rim, w.barrel, w.lip, w.nuts); w.spin.add(w.disc); w.camber.add(w.cal); return w;
    });
    // underglow: light on the ground, plus the tubes themselves
    this.glowU = { uC: { value: new THREE.Color() }, uC2: { value: new THREE.Color() }, uI: { value: 0 }, uT: { value: 0 }, uMode: { value: 0 }, uLift: { value: 0 } };
    this.glow = new THREE.Mesh(new THREE.PlaneGeometry(6.4, 9).rotateX(-Math.PI / 2), new THREE.ShaderMaterial({ uniforms: this.glowU, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, vertexShader: 'varying vec2 p; void main(){ p=position.xz; gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.); }',
      fragmentShader: `varying vec2 p; uniform vec3 uC,uC2; uniform float uI,uT,uMode,uLift; void main(){ vec2 q=abs(p)-vec2(.72,1.75); float d=length(max(q,0.))+min(max(q.x,q.y),0.); float g=d<0.?exp(d*2.2)*.85+.25:exp(-d*(3.1-uLift*4.)); g*=smoothstep(1.55,.4,d); vec3 c=uC; if(uMode>3.5){ float s=.5+.5*sin(atan(p.x,p.y)*2.-uT*5.); c=mix(uC,uC2,s); } else if(uMode>1.5&&uMode<2.5) c=mix(uC,uC2,.5+.5*sin(uT*2.2)); gl_FragColor=vec4(c*g*uI,1.); }` })); this.glow.position.y = .012; this.glow.renderOrder = 2; this.root.add(this.glow);
    this.tubeMat = new THREE.MeshBasicMaterial({ color: 0 }); this.tubes = add(merge([[.70, 0, .02, .02, 2.2, .165], [-.70, 0, .02, .02, 2.2, .165], [0, 1.85, 1.0, .02, .02, .168], [0, -1.9, 1.0, .02, .02, .20]].map(([x, z, w, h, d, y]) => { const g = new THREE.BoxGeometry(w, h, d); g.translate(x, y, z); return g; })), this.tubeMat);
    // soft contact shadow
    const sc = document.createElement('canvas'); sc.width = sc.height = 64; const c = sc.getContext('2d'), im = c.createImageData(64, 64); for (let y = 0; y < 64; y++) for (let x = 0; x < 64; x++) { const u = Math.max(0, Math.abs(x / 31.5 - 1) - .52) / .48, v = Math.max(0, Math.abs(y / 31.5 - 1) - .70) / .30, d = Math.min(1, Math.hypot(u, v)); im.data[(y * 64 + x) * 4 + 3] = 235 * (1 - d) ** 1.6; } c.putImageData(im, 0, 0);
    this.blob = new THREE.Mesh(new THREE.PlaneGeometry(2.35, 5.2).rotateX(-Math.PI / 2), new THREE.MeshBasicMaterial({ map: new THREE.CanvasTexture(sc), transparent: true, depthWrite: false, toneMapped: false })); this.blob.position.y = .008; this.blob.renderOrder = 1; this.root.add(this.blob);
    this.tips = []; this.last = {}; this.air = { y: 0, v: 0, target: 0 }; this.t = 0;
  }
  wheelParts(id) {
    if (this.wheelSrc[id]) return this.wheelSrc[id]; const p = readGlb(WHEEL[id], (n) => !n || !/^(barrel|tire)/.test(n)), g = { rim: merge(p.filter((q) => q.node === 'spokes').map((q) => q.geo)), hub: merge(p.filter((q) => q.node === 'hub').map((q) => q.geo)), nuts: merge(p.filter((q) => q.node === 'nut').map((q) => q.geo)) };
    let r = 0; const a = g.rim.attributes.position.array; for (let i = 0; i < a.length; i += 3) r = Math.max(r, Math.hypot(a[i + 1], a[i + 2])); g.r = r; return (this.wheelSrc[id] = g);
  }
  swap(m, g) { m.geometry.dispose(); m.geometry = g; }
  /** Rebuilds only what changed. */
  apply(b) {
    this.b = b; const s = b.s, L = this.last, ch = (k, v) => { const j = JSON.stringify(v); if (L[k] === j) return false; L[k] = j; return true; };
    for (const z in ZONES) if (ch('z' + z, b.zones[z] || b.zones.body)) setPaint(this.paint[z], b.zones[z] || b.zones.body);
    if (ch('rimc', b.rim)) setPaint(this.rimMat, b.rim); this.mat.caliper.color.set(b.caliper);
    if (ch('layers', b.layers)) this.livery.draw(b.layers);
    this.mat.projector.emissive.set(b.head); this.mat.projector.color.set(b.head); this.mat.taillight.emissive.set(b.tail); this.mat.taillight.color.set(b.tail).multiplyScalar(.25); this.mat.glass.color.set(b.glass); this.mat.glass.opacity = .28 + s.tint * .68;
    if (ch('flare', [b.parts.fender, s.fenderW])) this.deform(b.parts.fender === 'flare' ? s.fenderW : 0);
    if (ch('parts', [b.parts, s.wingH, s.wingW, s.wingA, s.frontOut, s.sideOut, s.fenderW, s.hoodH])) {
      const { geo, tips, hide } = buildParts(b, this.skins); this.tips = tips; for (const k in this.kit) { const l = geo[k] || [], m = this.kit[k]; m.visible = l.length > 0; if (l.length) this.swap(m, merge(l)); }
      for (const k in this.loose) for (const m of this.loose[k]) m.visible = !hide.has(k); this.shell.duck_lip.visible = !hide.has('duck_lip');
    }
    if (ch('wheel', [b.wheel, s.rim, s.rimW, s.dish, s.tyre, s.outF, s.outR])) this.buildWheels(b);
    if (ch('brake', b.t.brakes)) for (const w of this.wheels) { const k = [.92, 1, 1.12, 1.22][b.t.brakes]; w.disc.scale.set(1, k, k); w.cal.scale.set(1, k, k); }
    this.mat.disc.color.set(b.t.brakes === 3 ? '#4a4c50' : '#8a8d90');
    if (ch('plate', b.plate)) { const c = this.plateCv.getContext('2d'); c.fillStyle = '#ece8d6'; c.fillRect(0, 0, 256, 128); c.strokeStyle = '#173a6b'; c.lineWidth = 5; c.strokeRect(5, 5, 246, 118); c.fillStyle = '#173a6b'; c.textAlign = 'center'; c.font = '600 20px "Barlow Condensed"'; c.fillText('Meridian Isle', 128, 27); c.font = '600 72px "Barlow Condensed"'; c.fillText(b.plate || ' ', 128, 100, 232); this.plateTex.needsUpdate = true; }
    this.glowU.uC.value.set(b.neon.c); this.glowU.uC2.value.set(b.neon.c2); this.tubes.visible = this.glow.visible = b.neon.mode !== 'off'; this.glowU.uMode.value = { off: 0, steady: 1, pulse: 2, strobe: 3, chase: 4 }[b.neon.mode];
    this.R = wheelR(s); this.pose({});
  }
  deform(w) {
    for (const m of [this.shell.body, this.shell.kit, this.arch]) { const g = m.geometry, P = g.userData.p, N = g.userData.n, p = g.attributes.position.array, n = g.attributes.normal.array;
      for (let i = 0; i < P.length; i += 3) { const x = P[i], k = THREE.MathUtils.smoothstep(Math.abs(x), .50, .74); if (!k || !w) { p[i] = x; n[i] = N[i]; n[i + 1] = N[i + 1]; n[i + 2] = N[i + 2]; continue; } const sg = Math.sign(x), [d, gy, gz] = flare(P[i + 1], P[i + 2], w); p[i] = x + sg * d * k; const ny = N[i + 1] - gy * k * sg * N[i], nz = N[i + 2] - gz * k * sg * N[i], l = Math.hypot(N[i], ny, nz) || 1; n[i] = N[i] / l; n[i + 1] = ny / l; n[i + 2] = nz / l; }
      g.attributes.position.needsUpdate = g.attributes.normal.needsUpdate = true; g.computeBoundingSphere(); }
  }
  buildWheels(b) {
    const s = b.s, src = this.wheelParts(b.wheel), rr = s.rim * .0127, w = s.rimW / 2, R = wheelR(s), k = (rr - .004) / src.r, face = w - .072 - s.dish * Math.min(.13, w * 1.0);
    const sp = src.rim.clone().scale(1, k, k).translate(face, 0, 0), hub = src.hub.clone().translate(face, 0, 0), nuts = src.nuts.clone().translate(face, 0, 0);
    const barrel = lathe([[rr + .010, -w], [rr - .006, -w + .014], [rr - .022, -w + .04], [rr - .026, w - .07], [rr - .004, w - .045]]), lip = lathe([[rr - .006, w - .046], [rr - .002, w - .012], [rr + .011, w - .002], [rr + .013, w - .006], [rr + .010, w - .012]]);
    const sh = R - .012, mid = (rr + R) / 2, bul = Math.min(.014, (R - rr) * .2), side = (q) => [[rr + .006, q * (w - .006)], [rr + .016, q * (w + .001)], [mid, q * (w + bul)], [sh, q * (w - .002)], [R - .003, q * (w - .016)]], tread = []; const tw = w - .016; for (const gx of [-.55, -.18, .18, .55]) { const x = gx * tw; tread.push([R, x - .006], [R - .007, x - .005], [R - .007, x + .005], [R, x + .006]); }
    const tire = lathe([...side(-1), ...tread, ...side(1).reverse()], 56);
    for (const q of this.wheels) { this.swap(q.rim, merge([sp.clone(), hub.clone()])); this.swap(q.nuts, nuts.clone()); this.swap(q.barrel, barrel.clone()); this.swap(q.lip, lip.clone()); this.swap(q.tire, tire.clone()); q.cal.position.x = q.side * (face - .045 > -w ? Math.min(-.012, face - .05) : -.03); q.disc.position.x = q.cal.position.x; }
  }
  /** Per-frame pose. sim values are optional so the garage can use it too. */
  pose({ steer = 0, dive = 0, roll = 0, spinF = 0, spinR = 0, wob = 0 }) {
    const s = this.b.s, R = this.R, air = this.air.y, yf = s.rideF + air, yr = s.rideR + air, dy = R - .325; this.body.position.y = (yf + yr) / 2 + dy + wob; this.body.rotation.x = -Math.atan((yf - yr) / 2.57) - dive; this.body.rotation.z = roll;
    this.wheels.forEach((w, i) => { const o = w.front ? s.outF : s.outR, c = (w.front ? s.camF : s.camR) * Math.PI / 180; w.hub.position.set(w.side * (TRACK + o - (s.rimW - .22) * .25), R, AXLE[w.front ? 0 : 1]); w.steer.rotation.y = w.front ? steer : 0; w.camber.rotation.z = c * w.side; w.spin.rotation.x = w.front ? spinF : spinR; });
    this.glowU.uLift.value = yf;
  }
  /** Lights, neon and air suspension. o: { brake, lights 0..1, reverse } */
  tick(dt, o = {}) {
    this.t += dt; const b = this.b, m = b.neon.mode, t = this.t; const I = m === 'off' ? 0 : m === 'pulse' ? .55 + .45 * Math.sin(t * 2.2) : m === 'strobe' ? (t * 7 % 1 < .4 ? 1.3 : .04) : 1; this.glowU.uT.value = t; this.glowU.uI.value = I * b.s.neonI * 1.5; this.tubeMat.color.set(b.neon.c).multiplyScalar(I * b.s.neonI * 3);
    this.mat.taillight.emissiveIntensity = o.brake ? 5 : 1.0 * (o.lights ?? 1); this.mat.projector.emissiveIntensity = 5 * (o.lights ?? 1); this.mat.reverse.emissive?.set(o.reverse ? '#ffffff' : '#000000');
    const a = this.air; a.v += ((a.target - a.y) * 160 - a.v * 9) * dt; a.y += a.v * dt; const lo = -.125 - Math.min(b.s.rideF, b.s.rideR); if (a.y < lo) { if (a.v < -.5) this.hit = Math.min(1, -a.v / 2); a.y = lo; a.v *= -.25; }
  }
  /** Bounce, or drop and lift. */
  hop() { this.air.v += 1.5; } slam(on) { this.air.target = on ? -.2 : 0; }
}
