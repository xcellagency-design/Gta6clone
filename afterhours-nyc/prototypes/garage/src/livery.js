// Decals. Every layer is drawn into one atlas that the paint shader projects onto the car from six sides.
// Car space: x left, y up, z forward, metres.
import * as THREE from 'three';
export const ATLAS = { W: 2048, H: 2304, len: 4.8, y0: .1, y1: 1.3 };   // left 0-512, right 512-1024, top 1024-1877, front and back below
const K = ATLAS.W / ATLAS.len;

// Shapes are drawn about one metre wide, centred, y down.
const poly = (c, p) => { c.beginPath(); p.forEach(([x, y], i) => (i ? c.lineTo(x, y) : c.moveTo(x, y))); c.closePath(); c.fill(); };
const seeded = (s) => () => ((s = (s * 16807) % 2147483647) / 2147483647);
const DRAW = {
  stripe: (c) => c.fillRect(-.5, -.05, 1, .1),
  twin: (c) => { c.fillRect(-.5, -.075, 1, .06); c.fillRect(-.5, .015, 1, .06); },
  fade: (c, l) => { const g = c.createLinearGradient(-.5, 0, .5, 0); g.addColorStop(0, l.c); g.addColorStop(.35, l.c); g.addColorStop(1, l.c + '00'); c.fillStyle = g; c.fillRect(-.5, -.5, 1, 1); },
  flame: (c) => { c.beginPath(); c.moveTo(.5, .14); const t = [[-.5, .10], [-.12, .03], [-.40, -.02], [-.05, -.05], [-.48, -.13], [.02, -.13], [-.18, -.22], [.5, -.18]]; let px = .5, py = .14; for (const [x, y] of t) { c.bezierCurveTo(px + (x - px) * .5, py + (x < px ? .05 : -.02), x + (px - x) * .25, y + .03, x, y); px = x; py = y; } c.closePath(); c.fill(); },
  bolt: (c) => poly(c, [[-.5, .06], [-.05, -.16], [-.02, -.03], [.5, -.09], [.06, .15], [.02, .02]]),
  slash: (c) => { for (let i = 0; i < 4; i++) { const w = .19 - i * .045, x = -.42 + i * .24; poly(c, [[x, .22], [x + w, .22], [x + w + .2, -.22], [x + .2, -.22]]); } },
  splash: (c) => { const r = seeded(91); c.beginPath(); for (let i = 0; i <= 60; i++) { const a = i / 60 * Math.PI * 2, k = (i % 3 ? .13 : .16 + r() * .26), x = Math.cos(a) * k * 1.15, y = Math.sin(a) * k * .62; i ? c.lineTo(x, y) : c.moveTo(x, y); } c.fill(); for (let i = 0; i < 26; i++) { const a = r() * 6.28, d = .2 + r() * .28; c.beginPath(); c.arc(Math.cos(a) * d * 1.1, Math.sin(a) * d * .6, .004 + r() * .02, 0, 7); c.fill(); } },
  check: (c) => { for (let i = 0; i < 12; i++) for (let k = 0; k < 4; k++) if ((i + k) % 2 === 0) c.fillRect(-.5 + i / 12, -1 / 6 + k / 12, 1 / 12 + .001, 1 / 12 + .001); },
  hex: (c) => { const s = .052; for (let i = -7; i <= 7; i++) for (let k = -3; k <= 3; k++) { const x = i * s * 1.24, y = (k + (i % 2 ? .5 : 0)) * s * 1.42, q = 1 - Math.abs(x + .1) / .6; if (q <= .05) continue; c.beginPath(); for (let a = 0; a < 6; a++) c.lineTo(x + Math.cos(a * 1.0472) * s * .74 * q, y + Math.sin(a * 1.0472) * s * .74 * q); c.closePath(); c.fill(); } },
  star: (c) => { c.beginPath(); for (let i = 0; i < 10; i++) { const a = -Math.PI / 2 + i * Math.PI / 5, r = i % 2 ? .19 : .5; c.lineTo(Math.cos(a) * r, Math.sin(a) * r); } c.closePath(); c.fill(); },
  ring: (c) => { c.beginPath(); c.arc(0, 0, .5, 0, 7); c.arc(0, 0, .39, 0, 7, true); c.fill(); },
  arrow: (c) => { for (let i = 0; i < 3; i++) { const x = -.4 + i * .28; poly(c, [[x, -.2], [x + .13, -.2], [x + .3, 0], [x + .13, .2], [x, .2], [x + .17, 0]]); } },
  dots: (c) => { for (let i = 0; i < 26; i++) for (let k = 0; k < 11; k++) { const r = .021 * (1 - i / 26); c.beginPath(); c.arc(-.49 + i * .038, -.19 + k * .038 + (i % 2 ? .019 : 0), r, 0, 7); c.fill(); } },
  drop: (c) => { c.beginPath(); c.moveTo(-.5, .03); c.bezierCurveTo(-.1, -.11, .2, -.12, .5, -.05); c.bezierCurveTo(.2, -.02, 0, .05, -.5, .03); c.fill(); },
  text: (c, l) => { c.font = '600 1px "Barlow Condensed", sans-serif'; c.textAlign = 'center'; c.textBaseline = 'alphabetic'; const w = c.measureText(l.text || 'TEXT').width || 1; c.scale(1 / w, 1 / w); c.fillText(l.text || 'TEXT', 0, .35); },
};
export function drawShape(c, l) { c.fillStyle = l.c; c.globalAlpha = l.a ?? 1; DRAW[l.shape](c, l); }

export class Livery {
  constructor(scale = 1) {
    this.k = scale; this.cv = document.createElement('canvas'); this.cv.width = ATLAS.W * scale; this.cv.height = ATLAS.H * scale; this.ctx = this.cv.getContext('2d');
    this.tex = new THREE.CanvasTexture(this.cv); this.tex.colorSpace = THREE.SRGBColorSpace; this.tex.flipY = false; this.tex.anisotropy = 4;
  }
  draw(layers, ghost) {
    const c = this.ctx, q = this.k; c.setTransform(1, 0, 0, 1, 0, 0); c.clearRect(0, 0, this.cv.width, this.cv.height);
    const region = (x, y, w, h, fn) => { c.save(); c.setTransform(q, 0, 0, q, 0, 0); c.beginPath(); c.rect(x, y, w, h); c.clip(); fn(); c.restore(); };
    const put = (l, a, b, cc, d, e, f, unflip) => { c.save(); c.transform(a, b, cc, d, e, f); c.rotate(l.r * Math.PI / 180 * (unflip ? -1 : 1)); if (unflip) c.scale(-1, 1); c.scale(l.s * l.w, l.s); drawShape(c, l); c.restore(); };
    for (const l of layers) {
      const vy = (y) => (ATLAS.y1 - y) * K;
      if (l.face === 'side') {   // x: forward along the car. Shapes lean the same way on both sides, text always reads
        const t = l.shape === 'text';
        region(0, 512, 2048, 512, () => put(l, K, 0, 0, K, (l.x + 2.4) * K, 512 + vy(l.y)));
        if (l.both) region(0, 0, 2048, 512, () => put(l, -K, 0, 0, K, (2.4 - l.x) * K, vy(l.y), t));
      } else if (l.face === 'top') region(0, 1024, 2048, 853, () => put(l, 0, -K, -K, 0, (l.y + 2.4) * K, 1024 + 426.5 + l.x * -K));
      else { const ox = l.face === 'front' ? 426 : 1279; region(ox - 426, 1877, 853, 427, () => put(l, K, 0, 0, K, ox + l.x * K, 1877 + Math.min(427, vy(l.y) * .834))); }
    }
    this.tex.needsUpdate = true;
  }
}
/** Where on the car a tap landed, as layer coordinates. */
export function faceOf(p, n) {
  if (n.y > .62) return { face: 'top', x: -p.x, y: p.z }; if (Math.abs(n.x) > Math.abs(n.z)) return { face: 'side', x: p.z, y: p.y, left: n.x > 0 };
  return n.z > 0 ? { face: 'front', x: p.x, y: p.y } : { face: 'back', x: -p.x, y: p.y };
}
export const LIVERY_GLSL = /* glsl */`
vec4 livery(sampler2D t, vec3 p, vec3 n){ vec2 u; float K=${K.toFixed(4)};
  if(n.y>.62){ u=vec2((p.z+2.4)*K, 1450.5+p.x*K); if(abs(p.x)>.99) return vec4(0.); }
  else if(abs(n.x)>abs(n.z)){ float v=(1.3-p.y)*K; if(v<1.||v>510.) return vec4(0.); u= n.x>0.? vec2((2.4-p.z)*K, v) : vec2((p.z+2.4)*K, 512.+v); }
  else { float v=(1.3-p.y)*K*.834; if(v<1.||v>425.||abs(p.x)>.99) return vec4(0.); u= n.z>0.? vec2(426.+p.x*K,1877.+v) : vec2(1279.-p.x*K,1877.+v); }
  return textureGrad(t, u/vec2(2048.,2304.), dFdx(p.xz+p.y)*K/2048., dFdy(p.xz+p.y)*K/2304.); }`;
