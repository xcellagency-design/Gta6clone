import { test } from 'node:test'; import assert from 'node:assert/strict';
import { stock, clean, encode, decode, PRESETS, surprise, RANGE, ENGINES, INDUCTION, DRIVE, PARTS } from '../src/build.js';
import { Sim, specOf, measure, dyno } from '../src/sim.js';
const M = (f) => { const b = stock(); f && f(b); return measure(specOf(b)); }, mph = (v) => v * 2.23694;
const show = (n, m) => console.log(`  ${n.padEnd(20)} ${m.hp.toFixed(0)} hp ${m.nm.toFixed(0)} Nm ${m.kg.toFixed(0)} kg  0-60 ${m.t60?.toFixed(2)}  1/4 ${m.qm?.toFixed(2)}@${mph(m.qmV).toFixed(0)}  top ${mph(m.top).toFixed(0)} mph  60-0 ${m.stop.toFixed(1)} m`);

test('presets have believable numbers', () => { for (const k in PRESETS) { const m = measure(specOf(PRESETS[k]())); show(k, m); assert.ok(m.t60 > 1.8 && m.t60 < 9, k + m.t60); assert.ok(mph(m.top) > 120 && mph(m.top) < 280, k); assert.ok(m.stop > 20 && m.stop < 50); } });
test('every engine with every kind of boost drives', () => { for (const e in ENGINES) for (const i in INDUCTION) { const m = M((b) => { b.engine = e; b.ind = i; }); if (i === 'none') show(e, m); assert.ok(m.t60 !== null && m.t60 < 14 && Number.isFinite(m.top), e + i); } });
test('tuning has real consequences', () => {
  const a = M(); const short = M((b) => { b.s.final = 5.2; }), tall = M((b) => { b.s.final = 2.6; }); show('short gears', short); show('tall gears', tall);
  assert.ok(short.t60 < tall.t60, 'short gearing is quicker away'); assert.ok(M((b) => { b.engine = 'v8'; b.s.final = 5.4; }).top < M((b) => { b.engine = 'v8'; b.s.final = 3.2; }).top, 'short gearing costs top speed');
  assert.ok(M((b) => { b.t.weight = 3; }).t60 < a.t60, 'lighter is quicker'); assert.ok(M((b) => { b.t.tires = 3; }).stop < a.stop, 'slicks stop sooner'); assert.ok(M((b) => { b.t.brakes = 0; b.t.tires = 3; }).stop >= M((b) => { b.t.brakes = 3; b.t.tires = 3; }).stop);
  assert.ok(M((b) => { b.parts.wing = 'deck'; b.s.wingA = 22; }).top < a.top, 'a big wing costs top speed');
  const big = dyno(specOf(clean({ ind: 'big', engine: 'i4t', s: { boost: 1 } }))), small = dyno(specOf(clean({ ind: 'small', engine: 'i4t', s: { boost: 1 } }))); assert.ok(big.hp > small.hp && big.nmAt > small.nmAt);
});
test('too much boost overheats, safe boost does not', () => {
  const run = (boost, eng) => { const s = new Sim(specOf(clean({ engine: 'i6', ind: 'big', s: { boost }, t: { engine: eng } }))); let hot = 0; for (let t = 0; t < 40; t += 1 / 120) { s.step(1 / 120, { throttle: 1, brake: 0, steer: 0, tc: 1 }); hot = Math.max(hot, s.heat); } return hot; };
  assert.ok(run(1, 0) > 1, 'full boost on stock internals ' + run(1, 0)); assert.ok(run(.2, 0) < .95, 'mild boost ' + run(.2, 0)); assert.ok(run(.4, 3) < 1);
});
test('steers the right way, corners, slides and recovers', () => {
  const s = new Sim(specOf(stock())); s.vx = 20; s.wf = s.wr = 20 / .325; for (let i = 0; i < 120; i++) s.step(1 / 120, { throttle: .3, brake: 0, steer: 1 });
  assert.ok(s.h < -.2, 'right turn lowers the heading'); const g = Math.abs(s.ay) / 9.81; assert.ok(Math.abs(Math.atan2(s.vy, s.vx)) < .2, 'a stock car on a light throttle does not slide'); assert.ok(g > .75 && g < 1.4, 'corner g ' + g);
  for (const k in PRESETS) { const c = new Sim(specOf(PRESETS[k]())); c.vx = 24; c.wf = c.wr = 24 / .325; c.gear = 3; for (let i = 0; i < 70; i++) c.step(1 / 120, { throttle: .2, brake: 0, steer: 1, hand: true }); const slide = Math.abs(Math.atan2(c.vy, c.vx)); let worst = 0;
    for (let i = 0; i < 300; i++) { c.step(1 / 120, { throttle: .25, brake: 0, steer: 0, hand: false }); worst = Math.max(worst, Math.abs(Math.atan2(c.vy, Math.abs(c.vx)))); } const end = Math.abs(Math.atan2(c.vy, c.vx)); console.log(`  ${k}: handbrake slide ${(slide * 57.3).toFixed(0)}°, worst ${(worst * 57.3).toFixed(0)}°, after 2.5 s ${(end * 57.3).toFixed(1)}°`); assert.ok(slide > .12, k + ' slides'); assert.ok(end < .12, k + ' recovers'); }
});
test('holds a power slide on the drift build', () => { const s = new Sim(specOf(PRESETS.drift())); s.vx = 16; s.wf = s.wr = 50; s.gear = 2; let inSlide = 0, spun = false;
  for (let i = 0; i < 960; i++) { const a = Math.atan2(s.vy, s.vx); s.step(1 / 120, { throttle: 1, brake: 0, steer: i < 960 ? .75 : 0, hand: i < 30, tc: 0 }); if (Math.abs(a) > .2) inSlide++; if (s.vx < 0) spun = true; } console.log(`  sideways ${(inSlide / 120).toFixed(1)} of 8 s, spun ${spun}`); assert.ok(inSlide > 240 && !spun); });
test('stands still, reverses, and stays finite with random input', () => {
  const s = new Sim(specOf(stock())); for (let i = 0; i < 600; i++) s.step(1 / 120, { throttle: 0, brake: 0, steer: 0 }); assert.ok(Math.abs(s.vx) < .5, 'creep ' + s.vx);
  for (let i = 0; i < 480; i++) s.step(1 / 120, { throttle: 0, brake: 1, steer: 0 }); assert.ok(s.vx < -2, 'reverse ' + s.vx);
  let q = 7; const r = () => (q = (q * 16807) % 2147483647) / 2147483647;
  for (let n = 0; n < 60; n++) { const c = new Sim(specOf(surprise(r))); for (let i = 0; i < 2400; i++) { if (i % 40 === 0) c.in = { throttle: r(), brake: r() < .2 ? r() : 0, steer: r() * 2 - 1, hand: r() < .1, nos: r() < .3, tc: r() }; c.step(1 / 120, c.in); } for (const k of ['x', 'z', 'h', 'vx', 'vy', 'r', 'rpm', 'wf', 'wr', 'heat']) assert.ok(Number.isFinite(c[k]), k); assert.ok(c.speed < 140); }
});
test('nitrous: more shot is quicker but shorter', () => { const run = (shot) => { const s = new Sim(specOf(clean({ engine: 'i6', t: { nitrous: 1 }, s: { shot } }))); let t = 0; s.vx = 20; s.wf = s.wr = 61; s.gear = 3; while (s.nos > 0 && t < 60) { s.step(1 / 120, { throttle: 1, brake: 0, steer: 0, nos: true, tc: 1 }); t += 1 / 120; } return t; }; const a = run(50), b = run(200); console.log(`  50 hp lasts ${a.toFixed(1)} s, 200 hp ${b.toFixed(1)} s`); assert.ok(a > b * 2); });
test('share codes round-trip and bad input is made safe', () => {
  for (const k in PRESETS) assert.deepEqual(decode(encode(PRESETS[k]())), clean(PRESETS[k]()), k); console.log('  code length', encode(PRESETS.drift()).length);
  assert.equal(decode('nonsense'), null); assert.equal(decode('AH1-%%%'), null);
  const bad = clean({ s: { rim: 900, final: 'x' }, parts: { wing: '__proto__' }, zones: { body: { c: 'url(x)' } }, layers: [null, { shape: 'evil', c: '<b>' }], t: { engine: 99 }, plate: '<script>' });
  assert.equal(bad.s.rim, RANGE.rim[1]); assert.equal(bad.s.final, stock().s.final); assert.equal(bad.parts.wing, 'none'); assert.equal(bad.t.engine, 3); assert.equal(bad.plate, 'SCRIPT'); assert.equal(bad.layers.length, 1);
});
