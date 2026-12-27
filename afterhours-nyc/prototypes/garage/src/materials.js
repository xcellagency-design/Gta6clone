import * as THREE from 'three';
import { LIVERY_GLSL } from './livery.js';
const FIN = { gloss: 0, metallic: 1, matte: 2, pearl: 3, chrome: 4, shift: 5, carbon: 6 };
export const uLiv = { value: null }, uRainbow = { value: 0 };

/** Car paint: base colour, flakes, travel to a second colour, carbon weave and projected decals. */
export function paintMaterial(liv = true) {
  const m = new THREE.MeshPhysicalMaterial({ color: 0xffffff, clearcoat: 1, clearcoatRoughness: .03, side: THREE.DoubleSide });
  m.userData.u = { uC: { value: new THREE.Color() }, uD: { value: new THREE.Color() }, uFin: { value: 0 }, uLiv, uHasLiv: { value: liv ? 1 : 0 } };
  m.onBeforeCompile = (s) => {
    Object.assign(s.uniforms, m.userData.u);
    s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 vCar; varying vec3 vCarN;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvCar=position; vCarN=normal;');
    s.fragmentShader = s.fragmentShader.replace('#include <common>', `#include <common>
varying vec3 vCar; varying vec3 vCarN; uniform vec3 uC,uD; uniform float uFin,uHasLiv; uniform sampler2D uLiv; ${LIVERY_GLSL}
float h31(vec3 p){ p=fract(p*.1031); p+=dot(p,p.zyx+31.32); return fract((p.x+p.y)*p.z); }`)
      .replace('#include <lights_physical_fragment>', `
{ float nv=clamp(dot(normal,normalize(vViewPosition)),0.,1.), f=1.-nv; vec3 base=uC; vec3 cn=normalize(vCarN);
  float dist=length(vViewPosition), fl=h31(floor(vCar*900.)), near=clamp(1.-dist/9.,0.,1.);
  if(uFin>5.5){ vec2 q=(abs(cn.y)>.6?vCar.xz:(abs(cn.x)>abs(cn.z)?vCar.zy:vCar.xy))*42.; vec2 c=floor(q*2.); float a=mod(c.x+c.y,4.); float w=a<2.?abs(fract(q.x*2.)-.5):abs(fract(q.y*2.)-.5); float fade=clamp(1.4-dist*.16,0.,1.);
     base=mix(uC*1.15, mix(uC*.55,uC*1.9+.012,(a<2.?1.:.35)*(1.-w*1.2)),fade); metalnessFactor=.35; roughnessFactor=.42; }
  else if(uFin>4.5){ float t=clamp(f*1.7-.08,0.,1.); vec3 mid=mix(uC,uD,.5)+.10*sin(vec3(0.,2.1,4.2)+f*6.); base=t<.5?mix(uC,mid,t*2.):mix(mid,uD,t*2.-1.); base+=(fl-.5)*.10*near; metalnessFactor=.72; roughnessFactor=.30; }
  else if(uFin>3.5){ metalnessFactor=1.; roughnessFactor=.045; }
  else if(uFin>2.5){ base=mix(uC,uD,smoothstep(.15,.95,f)*.85)+(fl-.5)*.05*near; metalnessFactor=.5; roughnessFactor=.27; }
  else if(uFin>1.5){ metalnessFactor=.06; roughnessFactor=.62; }
  else if(uFin>.5){ base*=1.+(fl-.45)*.75*near; metalnessFactor=.82; roughnessFactor=.28; }
  else { metalnessFactor=0.; roughnessFactor=.34; }
  if(uHasLiv>.5){ vec4 l=livery(uLiv,vCar,cn); base=mix(base,l.rgb,l.a); metalnessFactor=mix(metalnessFactor,min(metalnessFactor,.12),l.a); }
  base=max(base,vec3(0.)); diffuseColor.rgb=base; }
#include <lights_physical_fragment>`);
  };
  return m;
}
export function setPaint(m, p) {
  const u = m.userData.u; u.uC.value.set(p.c); u.uD.value.set(p.d || p.c); u.uFin.value = FIN[p.f];
  m.clearcoat = p.f === 'matte' ? .06 : p.f === 'chrome' ? .25 : 1; m.clearcoatRoughness = p.f === 'matte' ? .55 : .03;
  const ir = p.f === 'shift' ? .9 : p.f === 'pearl' ? .28 : 0; if ((m.iridescence > 0) !== (ir > 0)) m.needsUpdate = true; m.iridescence = ir; m.iridescenceIOR = 1.7; m.iridescenceThicknessMinimum = 180; m.iridescenceThicknessMaximum = 520;
}
const std = (color, roughness, metalness = 0, o = {}) => new THREE.MeshStandardMaterial({ color, roughness, metalness, ...o });
export function carMaterials() {
  const D = { side: THREE.DoubleSide };
  return {
    grille: std('#08090a', .6, .2, D), trim: std('#0d0e10', .42, .1, D), carbon: null, interior: std('#17161a', .82, 0, D), chrome: std('#cfd3d8', .12, 1, D), bucket: std('#15171a', .3, .7, D), under: std('#070708', .9, 0, D),
    projector: std('#dfe6ee', .1, .2, { emissive: '#fff2dc', emissiveIntensity: 2.2 }), indicator: std('#7a3a08', .3, 0, { emissive: '#ff8a1a', emissiveIntensity: .15 }), lens_clear: std('#aab4bd', .05, 0, { transparent: true, opacity: .16, depthWrite: false }),
    gauge: std('#0b0d10', .5, 0, { emissive: '#cfe6ff', emissiveIntensity: .25 }), screen: std('#07090c', .3, 0, { emissive: '#3a6cff', emissiveIntensity: .3 }), glass: new THREE.MeshPhysicalMaterial({ color: '#101418', roughness: .04, metalness: 0, transparent: true, opacity: .45, side: THREE.DoubleSide, depthWrite: false, envMapIntensity: 1.3 }),
    headliner: std('#1d1d20', .9, 0, D), plate: std('#d9d6c8', .5), taillight: std('#4a0503', .22, 0, { emissive: '#ff1408', emissiveIntensity: 1.6 }), reverse: std('#cdd2d6', .3), marker: std('#6a2a05', .3, 0, { emissive: '#ff7a1a', emissiveIntensity: .5 }),
    rubber: std('#0b0b0c', .86, 0, D), disc: std('#8a8d90', .34, .9), caliper: std('#c8332b', .35, .1),
  };
}
