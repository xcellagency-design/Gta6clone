// Renderer, wet-ground mirror and the final picture (bloom, speed blur, colour).
import * as THREE from 'three';
const TRI = new THREE.BufferGeometry(); TRI.setAttribute('position', new THREE.Float32BufferAttribute([-1, -1, 0, 3, -1, 0, -1, 3, 0], 3));
const VS = 'varying vec2 uv_; void main(){ uv_=position.xy*.5+.5; gl_Position=vec4(position.xy,0.,1.); }';
export const QUALITY = { low: { scale: .75, msaa: 0, mirror: 0, bloom: 3, name: 'Light' }, mid: { scale: 1, msaa: 2, mirror: .4, bloom: 4, name: 'Medium' }, high: { scale: 1.5, msaa: 4, mirror: .6, bloom: 5, name: 'High' } };

export class View {
  constructor(canvas) {
    const r = this.r = new THREE.WebGLRenderer({ canvas, antialias: false, powerPreference: 'high-performance', stencil: false }); r.outputColorSpace = THREE.LinearSRGBColorSpace; r.toneMapping = THREE.NoToneMapping; r.shadowMap.enabled = true; r.shadowMap.type = THREE.PCFShadowMap; r.shadowMap.autoUpdate = false; r.info.autoReset = false;
    this.cam = new THREE.PerspectiveCamera(38, 1, .08, 2600); this.mcam = new THREE.PerspectiveCamera(); this.dyn = 1; this.quad = new THREE.Mesh(TRI); this.quad.frustumCulled = false; this.qs = new THREE.Scene(); this.qs.add(this.quad); this.qc = new THREE.OrthographicCamera();
    this.mir = { uMir: { value: null }, uMirM: { value: new THREE.Matrix4() }, uMirOn: { value: 0 } };
    const M = (fs, u) => new THREE.ShaderMaterial({ uniforms: u, vertexShader: VS, fragmentShader: 'varying vec2 uv_;\n' + fs, depthTest: false, depthWrite: false });
    this.mDown = M('uniform sampler2D t; uniform vec2 px; uniform float first; void main(){ vec3 c=texture2D(t,uv_).rgb*4.; c+=texture2D(t,uv_+px*vec2(1.,1.)).rgb+texture2D(t,uv_+px*vec2(-1.,1.)).rgb+texture2D(t,uv_+px*vec2(1.,-1.)).rgb+texture2D(t,uv_-px).rgb; c/=8.; if(first>.5){ float l=max(c.r,max(c.g,c.b)); c*=smoothstep(.75,2.2,l); c=min(c,vec3(14.)); } gl_FragColor=vec4(max(c,0.),1.); }', { t: { value: null }, px: { value: new THREE.Vector2() }, first: { value: 0 } });
    this.mUp = M('uniform sampler2D t,b; uniform vec2 px; uniform float w; void main(){ vec3 c=vec3(0.); for(int i=-1;i<=1;i++)for(int k=-1;k<=1;k++) c+=texture2D(t,uv_+px*vec2(float(i),float(k))).rgb*(i==0?2.:1.)*(k==0?2.:1.)/16.; gl_FragColor=vec4(texture2D(b,uv_).rgb+c*w,1.); }', { t: { value: null }, b: { value: null }, px: { value: new THREE.Vector2() }, w: { value: .85 } });
    this.fin = { t: { value: null }, bl: { value: null }, uBloom: { value: .11 }, uSpeed: { value: 0 }, uNos: { value: 0 }, uT: { value: 0 }, uExp: { value: 1.05 }, uC: { value: new THREE.Vector2(.5, .5) }, uAsp: { value: 1 }, uFade: { value: 1 } };
    this.mFin = M(`uniform sampler2D t,bl; uniform float uBloom,uSpeed,uNos,uT,uExp,uAsp,uFade; uniform vec2 uC;
vec3 agx(vec3 v){ const mat3 a=mat3(.842479062253094,.0423282422610123,.0423756549057051,.0784335999999992,.878468636469772,.0784336,.0792237451477643,.0791661274605434,.879142973793104); v=a*v; v=clamp(log2(max(v,1e-10)),-12.47393,4.026069); v=(v+12.47393)/16.5; vec3 x2=v*v,x4=x2*x2; v=15.5*x4*x2-40.14*x4*v+31.96*x4-6.868*x2*v+.4298*x2+.1191*v-.00232;
 float l=dot(v,vec3(.2126,.7152,.0722)); v=l+1.32*(pow(max(v,0.),vec3(1.16))-l); const mat3 b=mat3(1.19687900512017,-.0528968517574562,-.0529716355144438,-.0980208811401368,1.15190312990417,-.0980434501171241,-.0990297440797205,-.0989611768448433,1.15107367264116); return clamp(b*v,0.,1.); }
void main(){ vec2 d=uv_-uC; float r=length(d*vec2(uAsp,1.)); vec3 c; float s=uSpeed*smoothstep(.16,.85,r);
 if(s>.002){ c=vec3(0.); float j=fract(sin(dot(gl_FragCoord.xy,vec2(12.9898,78.233)))*43758.5453); for(int i=0;i<10;i++){ float k=(float(i)+j)/10.; vec2 u=uv_-d*k*s*.16; vec2 ca=d*uNos*.006; c+=vec3(texture2D(t,u+ca).r,texture2D(t,u).g,texture2D(t,u-ca).b); } c/=10.; } else c=texture2D(t,uv_).rgb;
 c+=texture2D(bl,uv_).rgb*uBloom; c*=uExp*(1.-.34*smoothstep(.45,1.15,r))*uFade; c=agx(c); float g=fract(sin(dot(gl_FragCoord.xy+uT*60.,vec2(12.9898,78.233)))*43758.5453)-.5; c+=g*.016; gl_FragColor=vec4(c,1.); }`, this.fin);
    this.setQuality('mid');
  }
  setQuality(q) { this.q = QUALITY[q]; this.qn = q; this.dyn = 1; this.resize(); }
  resize(w = this.w || innerWidth, h = this.h || innerHeight) {
    this.w = w; this.h = h; const k = Math.min(devicePixelRatio || 1, 2) >= 1.5 ? Math.min(this.q.scale, devicePixelRatio) : Math.min(this.q.scale, 1.25); let W = Math.round(w * k * this.dyn), H = Math.round(h * k * this.dyn); const cap = { low: 1.0e6, mid: 2.3e6, high: 4.5e6 }[this.qn], f = Math.min(1, Math.sqrt(cap / (W * H))); W = Math.max(2, W * f | 0); H = Math.max(2, H * f | 0); this.W = W; this.H = H;
    this.r.setPixelRatio(1); this.r.setSize(W, H, false); for (const t of [this.rt, this.mrt, ...(this.bl || [])]) t?.dispose(); const hf = { type: THREE.HalfFloatType, minFilter: THREE.LinearFilter, magFilter: THREE.LinearFilter };
    this.rt = new THREE.WebGLRenderTarget(W, H, { ...hf, samples: this.q.msaa, depthBuffer: true }); this.bl = []; for (let i = 0, a = W >> 1, b = H >> 1; i < this.q.bloom && a > 4 && b > 4; i++, a >>= 1, b >>= 1) this.bl.push(new THREE.WebGLRenderTarget(a, b, { ...hf, depthBuffer: false }), new THREE.WebGLRenderTarget(a, b, { ...hf, depthBuffer: false }));
    this.mrt = this.q.mirror ? new THREE.WebGLRenderTarget(Math.max(4, W * this.q.mirror | 0), Math.max(4, H * this.q.mirror | 0), { type: THREE.HalfFloatType, generateMipmaps: true, minFilter: THREE.LinearMipmapLinearFilter, magFilter: THREE.LinearFilter }) : null; this.mir.uMir.value = this.mrt?.texture || null; this.mir.uMirOn.value = this.mrt ? 1 : 0;
  }
  setFrame(offX = 0, offY = 0) { const c = this.cam; c.aspect = this.w / this.h; if (offX || offY) c.setViewOffset(this.w, this.h, offX, offY, this.w, this.h); else c.clearViewOffset(); c.updateProjectionMatrix(); this.fin.uAsp.value = c.aspect; }
  pass(m, to) { this.quad.material = m; this.r.setRenderTarget(to); this.r.render(this.qs, this.qc); }
  render(scene, o = {}) {
    const r = this.r, c = this.cam; r.info.reset(); c.updateMatrixWorld();
    if (this.mrt && o.mirror) {
      const v = this.mcam, p = new THREE.Vector3().setFromMatrixPosition(c.matrixWorld), f = new THREE.Vector3(0, 0, -1).transformDirection(c.matrixWorld), u = new THREE.Vector3(0, 1, 0).transformDirection(c.matrixWorld); p.y *= -1; f.y *= -1; u.y *= -1; u.multiplyScalar(1);
      v.position.copy(p); v.up.copy(u).negate().negate(); v.lookAt(p.clone().add(f)); v.updateMatrixWorld(); v.projectionMatrix.copy(c.projectionMatrix); v.projectionMatrixInverse.copy(c.projectionMatrixInverse);
      this.mir.uMirM.value.set(.5, 0, 0, .5, 0, .5, 0, .5, 0, 0, .5, .5, 0, 0, 0, 1).multiply(v.projectionMatrix).multiply(v.matrixWorldInverse);
      const vis = o.mirror.map((x) => x.visible); o.mirror.forEach((x) => { x.visible = false; }); this.mir.uMirOn.value = 0; const t = this.mir.uMir.value; this.mir.uMir.value = null; r.setRenderTarget(this.mrt); r.clear(); r.render(scene, v); this.mir.uMir.value = t; this.mir.uMirOn.value = 1; o.mirror.forEach((x, i) => { x.visible = vis[i]; });
    }
    r.setRenderTarget(this.rt); r.clear(); r.render(scene, c); this.calls = r.info.render.calls; this.tris = r.info.render.triangles;
    const B = this.bl, n = B.length / 2; let src = this.rt; for (let i = 0; i < n; i++) { const u = this.mDown.uniforms; u.t.value = src.texture; u.px.value.set(1 / src.width, 1 / src.height); u.first.value = i ? 0 : 1; this.pass(this.mDown, B[i * 2]); src = B[i * 2]; }
    for (let i = n - 2; i >= 0; i--) { const u = this.mUp.uniforms; u.t.value = src.texture; u.b.value = B[i * 2].texture; u.px.value.set(1 / src.width, 1 / src.height); this.pass(this.mUp, B[i * 2 + 1]); src = B[i * 2 + 1]; }
    this.fin.t.value = this.rt.texture; this.fin.bl.value = src.texture; this.pass(this.mFin, null);
  }
  /** Lowers the drawing size when frames take too long, and restores it when there is room. */
  adapt(ms) { this.avg = (this.avg ?? ms) * .95 + ms * .05; this.wait = (this.wait ?? 0) + ms; if (this.wait < 2500) return; const k = this.avg > 25 ? .85 : this.avg < 13.5 && this.dyn < 1 ? 1.1 : 1; const d = Math.min(1, Math.max(.45, this.dyn * k)); this.wait = 0; if (Math.abs(d - this.dyn) > .02) { this.dyn = d; this.resize(); this.setFrame(...(this.off || [])); } }
}
