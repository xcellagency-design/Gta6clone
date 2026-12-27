// What a car is made of: every choice the player can make, with defaults, presets and share codes.
// Pure data, no rendering. "Free choice, real consequences": nothing here is ever locked.

// curve: share of peak torque at rpm. kg: against the stock engine. fire: exhaust pulses, see audio.js
export const ENGINES = {
  i6:  { name: '2.6 inline six', note: 'Stock. Smooth and light on its feet', nm: 266, kg: 0, idle: 850, red: 7200, safe: 0.6, curve: [[600, .45], [1500, .67], [2500, .81], [3500, .91], [4500, .985], [5500, 1], [6300, .95], [7200, .80], [7800, .45]] },
  i4:  { name: '1.6 four', note: 'Tiny, light, loves revs', nm: 168, kg: -48, idle: 900, red: 8600, safe: 0.7, curve: [[600, .4], [2000, .72], [3500, .86], [5000, .95], [6500, 1], [7600, .97], [8600, .84], [9200, .4]] },
  i4t: { name: '2.0 four', note: 'Strong block, made for boost', nm: 212, kg: -30, idle: 850, red: 7600, safe: 1.3, curve: [[600, .45], [1800, .78], [3000, .93], [4200, 1], [5600, .97], [6800, .87], [7600, .72], [8200, .35]] },
  rot: { name: '1.3 twin rotor', note: 'Screams to 9,500, thirsty for boost', nm: 222, kg: -55, idle: 1000, red: 9500, safe: 1.0, curve: [[600, .25], [2000, .56], [4000, .80], [6000, .96], [7500, 1], [8600, .95], [9500, .82], [10100, .4]] },
  v6:  { name: '3.5 V6', note: 'Even pull everywhere', nm: 362, kg: 8, idle: 800, red: 7000, safe: 0.6, curve: [[600, .5], [1500, .78], [2800, .93], [4400, 1], [5600, .96], [7000, .78], [7600, .4]] },
  v8:  { name: '5.0 V8', note: 'Torque from the first stop light', nm: 548, kg: 52, idle: 750, red: 7200, safe: 0.5, curve: [[600, .52], [1500, .78], [2800, .92], [4400, 1], [5600, .97], [6700, .86], [7200, .77], [7800, .4]] },
  v8b: { name: '7.0 V8', note: 'Enormous, heavy over the nose', nm: 712, kg: 86, idle: 700, red: 6500, safe: 0.4, curve: [[600, .6], [1500, .84], [2600, .95], [3900, 1], [5000, .95], [6000, .82], [6500, .73], [7000, .4]] },
  v10: { name: '5.2 V10', note: 'From the V10 Prototype', nm: 534, kg: 38, idle: 950, red: 8700, safe: 0.4, curve: [[600, .4], [1500, .62], [2500, .76], [3500, .86], [5500, .99], [6500, 1], [7500, .96], [8700, .86], [9300, .45]] },
};
// peak: bar at the slider's 100 %. lo/hi: rpm where it wakes up and where it is full. lag: seconds
export const INDUCTION = {
  none:  { name: 'No boost', note: 'Instant throttle', max: 0, kg: 0 },
  small: { name: 'Small turbo', note: 'Early boost, runs out of breath', max: 1.3, lo: 1400, hi: 2700, lag: .28, choke: .14, kg: 14, turbo: true },
  big:   { name: 'Big turbo', note: 'Nothing, nothing, then everything', max: 2.6, lo: 3000, hi: 5200, lag: .85, choke: 0, kg: 22, turbo: true },
  twin:  { name: 'Twin turbo', note: 'The balanced one', max: 1.9, lo: 2000, hi: 3700, lag: .48, choke: .03, kg: 30, turbo: true },
  roots: { name: 'Roots blower', note: 'Full boost off idle, costs power to turn', max: 1.1, lo: 500, hi: 1500, lag: .04, choke: .1, kg: 40, drag: .055 },
  cent:  { name: 'Centrifugal blower', note: 'Boost climbs with the revs', max: 1.6, lo: 1000, hi: 7500, lag: .06, choke: 0, kg: 26, drag: .04 },
};
export const TIERS = {
  engine: ['Stock internals', 'Intake and exhaust', 'Cams and head work', 'Forged race build'],
  gearbox: ['Six speed', 'Short shift kit', 'Close ratio', 'Sequential'],
  suspension: ['Stock', 'Sport springs', 'Coilovers', 'Race dampers'],
  brakes: ['Stock', 'Sport pads', 'Big brake kit', 'Carbon ceramic'],
  tires: ['Street', 'Sport', 'Semi slick', 'Full slick'],
  weight: ['Full interior', 'Light seats', 'Stripped', 'Carbon shell'],
  nitrous: ['None', '3 kg bottle', '6 kg bottle', 'Twin bottles'],
};
/** Rolling radius of the tyre in metres. A bigger rim leaves less sidewall. */
export const wheelR = (s) => Math.min(.355, Math.max(.30, s.rim * .0127 + .01 + .03 + .16 * s.tyre));
export const DRIVE = { rwd: 'Rear', awd: 'All four', fwd: 'Front' };

export const FINISHES = { gloss: 'Gloss', metallic: 'Metallic', matte: 'Matte', pearl: 'Pearl', chrome: 'Chrome', shift: 'Iridescent', carbon: 'Carbon' };
export const ZONES = { body: 'Body', hood: 'Hood', roof: 'Roof', trunk: 'Trunk', kit: 'Bumpers, kit and wing', mirrors: 'Mirrors' };
export const PARTS = {
  front: { name: 'Front bumper', opts: { stock: 'Stock', lip: 'Street lip', gt: 'Time attack', maw: 'Big mouth', drift: 'Drift' } },
  rear: { name: 'Rear bumper', opts: { stock: 'Stock', diff: 'Street diffuser', race: 'Race tunnel', cut: 'Cut-out' } },
  skirt: { name: 'Side skirts', opts: { stock: 'Stock', blade: 'Blade', box: 'Deep box', wing: 'Winglets' } },
  hood: { name: 'Hood', opts: { stock: 'Stock', vent: 'Vented', cowl: 'Cowl induction', scoop: 'Twin scoop', blower: 'Blower through hood' } },
  fender: { name: 'Fenders', opts: { stock: 'Stock', flare: 'Smooth flare', bolt: 'Bolt-on wide body' } },
  wing: { name: 'Spoiler', opts: { none: 'None', duck: 'Ducktail', street: 'Street wing', gt: 'GT wing', swan: 'Swan neck', deck: 'Double deck' } },
  roof: { name: 'Roof', opts: { stock: 'Clean', scoop: 'Scoop', vortex: 'Vortex fins', shark: 'Shark fin' } },
  exhaust: { name: 'Exhaust', opts: { stock: 'Twin', quad: 'Quad', cannon: 'Single cannon', center: 'Center twin', side: 'Side exit' } },
};
export const WHEELS = { split5: 'Split five', mesh8: 'Mesh eight', solid6: 'Solid six', v10_y7: 'Twin seven', v10_mesh10: 'Mesh ten', v10_solid5: 'Solid five' };
export const SHAPES = { stripe: 'Stripe', twin: 'Twin stripe', fade: 'Fade', flame: 'Flame', bolt: 'Bolt', slash: 'Slash', splash: 'Splash', check: 'Checker', hex: 'Hex field', star: 'Star', ring: 'Ring', arrow: 'Chevron', dots: 'Halftone', drop: 'Blade', text: 'Text' };

// sliders: [min, max, step, unit]. Shown and clamped from here, so a share code can never break the car.
export const RANGE = {
  wingH: [0, .42, .01, 'm'], wingW: [.6, 1.15, .01, 'x'], wingA: [0, 22, .5, '°'], frontOut: [0, 1, .01, ''], sideOut: [0, 1, .01, ''], fenderW: [0, .13, .005, 'm'], hoodH: [.5, 1.6, .05, 'x'],
  rim: [16, 22, 1, 'in'], rimW: [.18, .36, .01, 'm'], dish: [0, 1, .01, ''], tyre: [0, 1, .01, ''],
  rideF: [-.115, .06, .005, 'm'], rideR: [-.115, .06, .005, 'm'], camF: [0, 14, .5, '°'], camR: [0, 14, .5, '°'], outF: [-.03, .12, .005, 'm'], outR: [-.03, .12, .005, 'm'],
  final: [2.4, 5.4, .02, ''], g1: [2.2, 4.4, .01, ''], g2: [1.4, 3, .01, ''], g3: [1, 2.2, .01, ''], g4: [.75, 1.7, .01, ''], g5: [.6, 1.4, .01, ''], g6: [.45, 1.2, .01, ''],
  boost: [0, 1, .01, ''], spring: [.5, 2.4, .02, 'x'], springBal: [-.3, .3, .01, ''], drift: [0, 1, .01, ''], brakeBias: [.45, .8, .01, ''], diff: [0, 1, .01, ''], lock: [28, 62, 1, '°'], shot: [25, 300, 5, 'hp'],
  tint: [0, 1, .01, ''], neonI: [.2, 2, .05, ''],
};
const HEX = /^#[0-9a-f]{6}$/i;

export function stock() {
  return {
    v: 1, name: 'Stock Vesper', plate: 'AFTRHRS',
    parts: { front: 'stock', rear: 'stock', skirt: 'stock', hood: 'stock', fender: 'stock', wing: 'none', roof: 'stock', exhaust: 'stock' },
    s: {
      wingH: .16, wingW: .9, wingA: 8, frontOut: .3, sideOut: .3, fenderW: .05, hoodH: 1, rim: 17, rimW: .22, dish: .25, tyre: .45, rideF: 0, rideR: 0, camF: .5, camR: 1, outF: 0, outR: 0,
      final: 3.92, g1: 3.45, g2: 2.05, g3: 1.42, g4: 1.08, g5: .86, g6: .69, boost: .5, spring: 1, springBal: 0, drift: 0, brakeBias: .64, diff: .35, lock: 36, shot: 75, tint: .25, neonI: 1,
    },
    zones: { body: { f: 'pearl', c: '#5a0f1a', d: '#7a1c3a' }, hood: null, roof: null, trunk: null, kit: null, mirrors: null },   // null: same as the body
    wheel: 'split5', rim: { f: 'metallic', c: '#8d9094' }, caliper: '#c8332b',
    layers: [],
    neon: { mode: 'off', c: '#22c8ff', c2: '#ff2f8e' }, head: '#fff2dc', tail: '#ff1408', flame: '#ff7a1a', glass: '#101418',
    engine: 'i6', ind: 'none', drive: 'rwd', t: { engine: 0, gearbox: 0, suspension: 0, brakes: 0, tires: 0, weight: 0, nitrous: 0 },
  };
}
const edit = (f) => { const b = stock(); f(b); return b; };
const layer = (shape, face, x, y, s, r, c, o = {}) => ({ shape, face, x, y, s, w: 1, r, c, a: 1, both: true, text: '', ...o });
export const PRESETS = {
  stock: stock,
  attack: () => edit((b) => { b.name = 'Bay Parkway'; b.plate = 'BAYPKWY'; b.engine = 'i4t'; b.ind = 'big'; b.drive = 'awd'; b.t = { engine: 3, gearbox: 3, suspension: 3, brakes: 3, tires: 3, weight: 3, nitrous: 0 };
    b.parts = { front: 'gt', rear: 'race', skirt: 'wing', hood: 'vent', fender: 'bolt', wing: 'swan', roof: 'vortex', exhaust: 'cannon' };
    Object.assign(b.s, { wingH: .3, wingW: 1.08, wingA: 13, frontOut: .8, sideOut: .7, fenderW: .085, rim: 18, rimW: .3, dish: .45, rideF: -.055, rideR: -.045, camF: 3, camR: 2, outF: .06, outR: .07, boost: .62, spring: 1.8, final: 3.7, diff: .6, tint: .5 });
    b.zones.body = { f: 'gloss', c: '#e9ece6', d: '#ffffff' }; b.zones.hood = { f: 'carbon', c: '#16181a', d: '#2a2d30' }; b.zones.roof = { f: 'carbon', c: '#16181a', d: '#2a2d30' }; b.zones.kit = { f: 'gloss', c: '#10483d', d: '#10483d' };
    b.wheel = 'v10_mesh10'; b.rim = { f: 'gloss', c: '#c9a227' };
    b.layers = [layer('slash', 'side', -.55, .52, 1.5, 0, '#10483d'), layer('slash', 'side', -.2, .45, 1.1, 0, '#f2b51d'), layer('text', 'side', .02, .52, .3, 0, '#10231e', { text: '27' }), layer('twin', 'top', 0, 0, 4.6, 90, '#10483d')]; }),
  slam: () => edit((b) => { b.name = 'Sunrise Slam'; b.plate = 'SO LOW'; b.engine = 'v8'; b.ind = 'roots'; b.t = { engine: 1, gearbox: 1, suspension: 2, brakes: 1, tires: 1, weight: 0, nitrous: 1 };
    b.parts = { front: 'lip', rear: 'diff', skirt: 'blade', hood: 'cowl', fender: 'flare', wing: 'duck', roof: 'stock', exhaust: 'quad' };
    Object.assign(b.s, { frontOut: .35, sideOut: .4, fenderW: .07, rim: 21, rimW: .29, dish: .8, tyre: .1, rideF: -.105, rideR: -.105, camF: 6, camR: 7, outF: .05, outR: .065, tint: .85, final: 3.3, boost: .45 });
    b.zones.body = { f: 'shift', c: '#241a4a', d: '#1fa38f' }; b.wheel = 'mesh8'; b.rim = { f: 'chrome', c: '#dfe3e6' }; b.neon = { mode: 'pulse', c: '#8a4dff', c2: '#19d3c5' };
    b.layers = [layer('fade', 'side', -1.2, .5, 2.2, 0, '#0c0a18', { a: .85 })]; }),
  drift: () => edit((b) => { b.name = 'Cross Bay Sideways'; b.plate = 'SIDEWYS'; b.engine = 'rot'; b.ind = 'twin'; b.t = { engine: 2, gearbox: 2, suspension: 2, brakes: 2, tires: 1, weight: 2, nitrous: 2 };
    b.parts = { front: 'drift', rear: 'cut', skirt: 'box', hood: 'scoop', fender: 'bolt', wing: 'street', roof: 'scoop', exhaust: 'side' };
    Object.assign(b.s, { wingH: .2, wingA: 6, frontOut: .5, fenderW: .075, rim: 18, rimW: .28, dish: .7, tyre: .3, rideF: -.06, rideR: -.05, camF: 6, camR: 1.5, outF: .06, outR: .06, drift: .7, lock: 55, diff: .95, boost: .6, final: 4.3, spring: 1.35, shot: 100 });
    b.zones.body = { f: 'metallic', c: '#0f56b8', d: '#2f8cf0' }; b.zones.kit = { f: 'matte', c: '#f2b51d', d: '#f2b51d' }; b.wheel = 'v10_solid5'; b.rim = { f: 'gloss', c: '#f4f4f0' }; b.neon = { mode: 'steady', c: '#ffb21a', c2: '#ff3a2a' }; b.flame = '#3aa0ff';
    b.layers = [layer('splash', 'side', -.7, .5, 1.5, 0, '#f2b51d'), layer('bolt', 'side', .35, .5, .8, -12, '#ffffff'), layer('check', 'top', 0, 1.35, 1.1, 0, '#0a1a33', { a: .9 })]; }),
};

const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
const pick = (v, set, d) => (Object.prototype.hasOwnProperty.call(set, v) ? v : d);
const hex = (v, d) => (HEX.test(v) ? v : d);
const num = (v, d, a, b) => (Number.isFinite(+v) && v !== null && v !== '' ? clamp(+v, a, b) : d);
export const MODES = { off: 'Off', steady: 'Steady', pulse: 'Pulse', strobe: 'Strobe', chase: 'Chase' };
export const FACES = { side: 'Side', top: 'Top', front: 'Front', back: 'Back' };

/** Any input (old save, pasted code) to a complete, valid build. */
export function clean(q) {
  const d = stock(); if (!q || typeof q !== 'object') return d;
  const o = (v) => (v && typeof v === 'object' ? v : {});
  const paint = (z, e) => (z ? { f: pick(z.f, FINISHES, e.f), c: hex(z.c, e.c), d: hex(z.d, e.d || e.c) } : null);
  const b = { ...d, name: String(q.name ?? d.name).slice(0, 28), plate: String(q.plate ?? d.plate).toUpperCase().replace(/[^A-Z0-9 ]/g, '').slice(0, 8) };
  b.parts = {}; for (const k in PARTS) b.parts[k] = pick(o(q.parts)[k], PARTS[k].opts, d.parts[k]);
  b.s = {}; for (const k in RANGE) b.s[k] = num(o(q.s)[k], d.s[k], RANGE[k][0], RANGE[k][1]);
  b.zones = {}; for (const k in ZONES) b.zones[k] = k === 'body' ? paint(o(q.zones).body, d.zones.body) || d.zones.body : paint(o(q.zones)[k], d.zones.body);
  b.wheel = pick(q.wheel, WHEELS, d.wheel); b.rim = { f: pick(o(q.rim).f, FINISHES, 'metallic'), c: hex(o(q.rim).c, d.rim.c) };
  for (const k of ['caliper', 'head', 'tail', 'flame', 'glass']) b[k] = hex(q[k], d[k]);
  b.neon = { mode: pick(o(q.neon).mode, MODES, 'off'), c: hex(o(q.neon).c, d.neon.c), c2: hex(o(q.neon).c2, d.neon.c2) };
  b.engine = pick(q.engine, ENGINES, 'i6'); b.ind = pick(q.ind, INDUCTION, 'none'); b.drive = pick(q.drive, DRIVE, 'rwd');
  b.t = {}; for (const k in TIERS) b.t[k] = Math.round(num(o(q.t)[k], 0, 0, 3));
  b.layers = (Array.isArray(q.layers) ? q.layers : []).slice(0, 40).filter((l) => l && typeof l === 'object').map((l) => ({
    shape: pick(l.shape, SHAPES, 'stripe'), face: pick(l.face, FACES, 'side'), x: num(l.x, 0, -2.4, 2.4), y: num(l.y, .5, -2.4, 2.4), s: num(l.s, 1, .05, 6), w: num(l.w, 1, .1, 5), r: num(l.r, 0, -180, 180), c: hex(l.c, '#ffffff'), a: num(l.a, 1, .05, 1), both: l.both !== false, text: String(l.text ?? '').slice(0, 14),
  }));
  return b;
}

// Share code: only what differs from stock, so codes stay short.
const diff = (a, b) => { const r = {}; for (const k in a) if (JSON.stringify(a[k]) !== JSON.stringify(b[k])) r[k] = a[k]; return r; };
export function encode(b) {
  const d = stock(); const q = diff(b, d);
  for (const k of ['parts', 's', 'zones', 't']) if (q[k]) q[k] = diff(b[k], d[k]);
  const bytes = new TextEncoder().encode(JSON.stringify(q)); let s = ''; for (const c of bytes) s += String.fromCharCode(c);
  return 'AH1-' + btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}
export function decode(code) {
  const m = String(code).trim().match(/AH1-([\w-]+)/); if (!m) return null;
  try {
    const q = JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(m[1].replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0)))); const d = stock();
    for (const k of ['parts', 's', 'zones', 't']) q[k] = { ...d[k], ...(q[k] || {}) };
    return clean({ ...d, ...q });
  } catch { return null; }
}
/** A random but presentable car. */
export function surprise(rnd = Math.random) {
  const any = (o) => { const k = Object.keys(o); return k[Math.floor(rnd() * k.length)]; }, u = (a, b) => a + (b - a) * rnd();
  const hsl = (h, s, l) => { const f = (n) => { const k = (n + h * 12) % 12; return Math.round(255 * (l - s * Math.min(l, 1 - l) * Math.max(-1, Math.min(k - 3, 9 - k, 1)))).toString(16).padStart(2, '0'); }; return '#' + f(0) + f(8) + f(4); };
  const b = stock(), h = rnd(), h2 = (h + u(.35, .6)) % 1; b.name = 'Wild card'; b.plate = 'WILD ' + Math.floor(u(10, 99));
  for (const k in PARTS) b.parts[k] = any(PARTS[k].opts);
  b.zones.body = { f: any(FINISHES), c: hsl(h, u(.5, .9), u(.15, .5)), d: hsl(h2, .8, .5) }; if (rnd() < .5) b.zones.hood = { f: 'carbon', c: '#16181a', d: '#2a2d30' }; if (rnd() < .5) b.zones.kit = { f: 'gloss', c: hsl(h2, .7, .3), d: hsl(h2, .7, .4) };
  b.wheel = any(WHEELS); b.rim = { f: any({ gloss: 1, metallic: 1, chrome: 1 }), c: hsl(rnd(), rnd() * .5, u(.4, .85)) };
  Object.assign(b.s, { rim: Math.round(u(17, 21)), rimW: u(.22, .32), dish: rnd(), tyre: u(.05, .5), fenderW: u(.03, .1), camF: u(0, 6), camR: u(0, 6), outF: u(0, .07), outR: u(0, .08), wingH: u(.08, .35), wingA: u(0, 16), boost: u(.3, .8), frontOut: rnd(), sideOut: rnd(), tint: rnd() });
  b.s.rideF = b.s.rideR = u(-.1, 0); b.engine = any(ENGINES); b.ind = any(INDUCTION); b.drive = any(DRIVE); for (const k in TIERS) b.t[k] = Math.floor(rnd() * 4);
  b.neon = { mode: any(MODES), c: hsl(h2, 1, .55), c2: hsl(h, 1, .55) };
  for (let i = 0, n = Math.floor(u(0, 3)); i < n; i++) b.layers.push(layer(any({ slash: 1, flame: 1, splash: 1, bolt: 1, dots: 1, fade: 1 }), 'side', u(-1, .6), u(.4, .6), u(.8, 1.8), u(-10, 10), hsl(i ? h : h2, .8, u(.3, .8))));
  return clean(b);
}
