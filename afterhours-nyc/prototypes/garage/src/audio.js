// All sound is made here, in the browser. No recordings.
import { ENGINES } from './build.js';
// firing order spacing and loudness over one engine cycle (720 degrees). Uneven V8 bursts give the burble
const FIRE = {
  i4: { n: [0, 180, 360, 540], a: [1, .93, .97, .9], ex: 105, q: 7 }, i4t: { n: [0, 180, 360, 540], a: [1, .9, .96, .92], ex: 92, q: 6 }, i6: { n: [0, 120, 240, 360, 480, 600], a: [1, .95, .98, .93, .97, .95], ex: 125, q: 8 },
  rot: { n: [0, 180, 360, 540], a: [1, .82, .98, .85], ex: 165, q: 3.2, buzz: 1 }, v6: { n: [0, 120, 240, 360, 480, 600], a: [1, .78, .96, .8, .98, .76], ex: 100, q: 5 }, v8: { n: [0, 90, 180, 270, 360, 450, 540, 630], a: [1, .55, .95, .92, .5, .98, .6, .9], ex: 74, q: 4 },
  v8b: { n: [0, 90, 180, 270, 360, 450, 540, 630], a: [1, .45, .98, .95, .42, 1, .5, .92], ex: 58, q: 3.4 }, v10: { n: [0, 90, 144, 234, 288, 378, 432, 522, 576, 666], a: [1, .9, .96, .92, .98, .9, .95, .93, .97, .9], ex: 150, q: 8 },
};
export class Audio {
  constructor() { this.on = true; this.vol = .8; }
  /** Must be called from a click or key press. */
  start() {
    if (this.c) { this.c.resume?.(); return; } const C = window.AudioContext || window.webkitAudioContext; if (!C) return; let c; try { c = this.c = new C({ latencyHint: 'interactive' }); } catch { return; }
    this.master = c.createGain(); this.master.gain.value = this.on ? this.vol : 0; const comp = c.createDynamicsCompressor(); comp.threshold.value = -14; comp.ratio.value = 5; this.master.connect(comp); comp.connect(c.destination);
    const n = this.noise = c.createBuffer(1, c.sampleRate * 2, c.sampleRate), d = n.getChannelData(0); let b = 0; for (let i = 0; i < d.length; i++) { d[i] = Math.random() * 2 - 1; } this.pink = c.createBuffer(1, c.sampleRate * 2, c.sampleRate); const e = this.pink.getChannelData(0); for (let i = 0; i < e.length; i++) { b = b * .96 + (Math.random() * 2 - 1) * .04; e[i] = b * 4; }
    const loop = (buf, type, f, q = 1) => { const s = c.createBufferSource(), fl = c.createBiquadFilter(), g = c.createGain(); s.buffer = buf; s.loop = true; fl.type = type; fl.frequency.value = f; fl.Q.value = q; g.gain.value = 0; s.connect(fl).connect(g).connect(this.master); s.start(0, Math.random()); return { s, f: fl, g }; };
    this.eng = c.createGain(); this.eng.gain.value = 0; this.body = c.createBiquadFilter(); this.body.type = 'lowpass'; this.body.frequency.value = 900; this.body.Q.value = .6; const sh = c.createWaveShaper(), cv = new Float32Array(1024); for (let i = 0; i < 1024; i++) { const x = i / 511.5 - 1; cv[i] = Math.tanh(x * 2.6) / Math.tanh(2.6); } sh.curve = cv; this.drive = c.createGain(); this.drive.gain.value = .7; this.drive.connect(sh); sh.connect(this.body); const hp = c.createBiquadFilter(); hp.type = 'highpass'; hp.frequency.value = 38; this.body.connect(hp); hp.connect(this.eng); this.eng.connect(this.master);
    this.intake = loop(this.noise, 'bandpass', 600, 1.2); this.whist = c.createOscillator(); this.whist.type = 'sine'; this.whistG = c.createGain(); this.whistG.gain.value = 0; this.whist.connect(this.whistG).connect(this.master); this.whist.start(); this.whistN = loop(this.noise, 'bandpass', 5000, 6);
    this.sc = c.createOscillator(); this.sc.type = 'sawtooth'; const sf = c.createBiquadFilter(); sf.type = 'bandpass'; sf.Q.value = 2.4; sf.frequency.value = 2200; this.scF = sf; this.scG = c.createGain(); this.scG.gain.value = 0; this.sc.connect(sf).connect(this.scG).connect(this.master); this.sc.start();
    this.sq = loop(this.pink, 'bandpass', 900, 5); this.sq2 = c.createOscillator(); this.sq2.type = 'triangle'; this.sq2G = c.createGain(); this.sq2G.gain.value = 0; this.sq2.connect(this.sq2G).connect(this.master); this.sq2.start(); this.wind = loop(this.pink, 'lowpass', 500, .3); this.road = loop(this.pink, 'lowpass', 160, .4); this.hiss = loop(this.noise, 'highpass', 3500, .5); this.scr = loop(this.noise, 'bandpass', 2600, 2);
    this.set(this.engine || 'i6'); c.resume?.();
  }
  set(id) {
    this.engine = id; if (!this.c || this.loaded === id) return; this.loaded = id; const c = this.c, F = FIRE[id], sr = c.sampleRate; this.src?.stop(); const base = this.base = 1500, cyc = 120 / base, reps = 10, N = Math.round(cyc * reps * sr), buf = c.createBuffer(1, N, sr), d = buf.getChannelData(0); let seed = 3; const r = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
    // each cylinder: a pressure pulse that rings in the pipe, a little different every time
    for (let k = 0; k < reps; k++) F.n.forEach((deg, i) => { const t0 = (k + deg / 720 + (r() - .5) * .0022) * cyc, a = F.a[i] * (.88 + r() * .24), len = Math.min(cyc * .75, .055), n0 = Math.floor(t0 * sr), L = Math.floor(len * sr); let z = 0; for (let j = 0; j < L; j++) { const t = j / sr, e = Math.exp(-t * (F.q * 11 + 28)), hit = Math.exp(-t * 520); z += ((r() * 2 - 1) - z) * .30; const v = a * (Math.sin(6.2832 * F.ex * t) * e + Math.sin(6.2832 * F.ex * 2.7 * t + i) * e * .42 + z * hit * 1.5 + z * e * .28 + (F.buzz ? Math.sign(Math.sin(6.2832 * F.ex * 3.1 * t)) * e * .16 : 0)); d[((n0 + j) % N + N) % N] += v; } });
    let m = 0; for (let i = 0; i < N; i++) m = Math.max(m, Math.abs(d[i])); for (let i = 0; i < N; i++) d[i] /= m; const s = this.src = c.createBufferSource(); s.buffer = buf; s.loop = true; s.connect(this.drive); s.start();
  }
  mute(m) { this.on = !m; if (this.c) this.master.gain.setTargetAtTime(this.on ? this.vol : 0, this.c.currentTime, .05); }
  /** e: rpm, red, thr, boost, max, ind, speed, slip, wet, nos, scrape, run */
  update(e) {
    if (!this.c) return; const c = this.c, t = c.currentTime, S = (p, v, k = .04) => p.setTargetAtTime(v, t, k), u = e.rpm / e.red, on = e.run ? 1 : 0;
    if (this.src) this.src.playbackRate.setTargetAtTime(Math.max(.2, e.rpm / this.base), t, .018); S(this.eng.gain, on * (.13 + .20 * e.thr + .14 * u) * (e.far || 1)); S(this.drive.gain, .5 + e.thr * 1.1); S(this.body.frequency, 380 + u * 2600 + e.thr * (900 + u * 3800)); S(this.intake.g.gain, on * e.thr * u * .045); S(this.intake.f.frequency, 350 + u * 1500);
    const turbo = e.ind?.turbo, sc = e.ind && e.ind.max && !turbo, b = e.boost || 0; S(this.whist.frequency, 2400 + b * 3600 + u * 1700, .12); S(this.whistG.gain, on * (turbo ? Math.min(.022, b * .014) : 0)); S(this.whistN.g.gain, on * (turbo ? Math.min(.05, b * .025) : 0)); S(this.whistN.f.frequency, 3200 + b * 2600, .1); S(this.sc.frequency, e.rpm / 60 * (e.ind?.lo > 800 ? 21 : 11.5)); S(this.scF.frequency, 900 + e.rpm * .42); S(this.scG.gain, on * (sc ? (.012 + e.thr * .05) * u : 0));
    const v = e.speed || 0, sl = e.slip || 0; S(this.sq.g.gain, Math.min(.42, sl * .34)); S(this.sq.f.frequency, 700 + Math.min(700, v * 18)); S(this.sq2.frequency, 640 + Math.sin(t * 31) * 22 + v * 5); S(this.sq2G.gain, Math.min(.022, sl * .016)); S(this.wind.g.gain, Math.min(.5, v * v * .00016)); S(this.wind.f.frequency, 250 + v * 16); S(this.road.g.gain, Math.min(.35, v * .009)); S(this.hiss.g.gain, e.nos ? .11 : 0, .03); S(this.scr.g.gain, e.scrape ? .16 : 0, .02);
  }
  burst(buf, type, f0, f1, q, vol, dur, delay = 0) { if (!this.c) return; const c = this.c, t = c.currentTime + delay, s = c.createBufferSource(), f = c.createBiquadFilter(), g = c.createGain(); s.buffer = buf; f.type = type; f.Q.value = q; f.frequency.setValueAtTime(f0, t); f.frequency.exponentialRampToValueAtTime(Math.max(20, f1), t + dur); g.gain.setValueAtTime(.0001, t); g.gain.exponentialRampToValueAtTime(vol, t + .008); g.gain.exponentialRampToValueAtTime(.0001, t + dur); s.connect(f).connect(g).connect(this.master); s.start(t, Math.random()); s.stop(t + dur + .05); }
  blow(k, big) { if (!this.c) return; if (big) { for (let i = 0; i < 5; i++) this.burst(this.noise, 'bandpass', 2600 - i * 260, 900, 1.6, .22 * k * (1 - i * .15), .07, i * .062); } else this.burst(this.noise, 'bandpass', 5200, 1300, 1.1, .26 * k, .34); }
  pop(k = 1) { if (!this.c) return; this.burst(this.pink, 'lowpass', 1500, 120, .8, .75 * k, .13); this.burst(this.noise, 'bandpass', 2300, 500, .9, .22 * k, .07); }
  hit(v) { if (!this.c) return; const k = Math.min(1, v / 14); this.burst(this.pink, 'lowpass', 900, 60, .7, .3 + .7 * k, .28); this.burst(this.noise, 'bandpass', 3000, 700, 3, .15 + .3 * k, .20); }
  shift() { this.burst(this.noise, 'bandpass', 900, 300, 3, .10, .06); }
  air(up) { this.burst(this.noise, 'highpass', up ? 1800 : 4200, up ? 4200 : 1400, .7, .10, .5); }
  purge() { this.burst(this.noise, 'highpass', 5200, 2600, .6, .22, .9); }
  tick() { if (!this.c) return; const c = this.c, t = c.currentTime, o = c.createOscillator(), g = c.createGain(); o.frequency.setValueAtTime(1500, t); o.frequency.exponentialRampToValueAtTime(700, t + .03); g.gain.setValueAtTime(.05, t); g.gain.exponentialRampToValueAtTime(.0001, t + .05); o.connect(g).connect(this.master); o.start(t); o.stop(t + .06); }
  /** Falls quiet when the page is hidden. */
  sleep(z) { if (this.c) z ? this.c.suspend?.() : this.c.resume?.(); }
}
export { ENGINES };
