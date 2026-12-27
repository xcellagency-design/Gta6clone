// Shared shader pieces: noise and the wet-surface mirror lookup.
export const NOISE = /* glsl */`
float h21(vec2 p){ p=fract(p*vec2(123.34,456.21)); p+=dot(p,p+45.32); return fract(p.x*p.y); }
float vn(vec2 p){ vec2 i=floor(p),f=fract(p); f=f*f*(3.-2.*f); return mix(mix(h21(i),h21(i+vec2(1.,0.)),f.x),mix(h21(i+vec2(0.,1.)),h21(i+vec2(1.,1.)),f.x),f.y); }
float fbm(vec2 p){ float s=0.,a=.5; for(int i=0;i<4;i++){ s+=a*vn(p); p=p*2.03+17.1; a*=.5; } return s; }`;
/** Adds a mirror term to a standard material. The hook must set wetK (0..1), rough lod and bump before use. */
export function mirrored(m, mir, uniforms, vertexHead, albedo, reflect = '') {
  m.onBeforeCompile = (s) => {
    Object.assign(s.uniforms, mir, uniforms);
    s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 vW;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvW=(modelMatrix*vec4(position,1.)).xyz;');
    s.fragmentShader = s.fragmentShader.replace('#include <common>', `#include <common>\nvarying vec3 vW; uniform sampler2D uMir; uniform mat4 uMirM; uniform float uMirOn; ${NOISE}\n${vertexHead}\nfloat wetK=0.,lodK=2.; vec2 bumpK=vec2(0.); vec3 glowK=vec3(0.);`)
      .replace('#include <color_fragment>', `#include <color_fragment>\n${albedo}`).replace('#include <roughnessmap_fragment>', 'float roughnessFactor=mix(roughness,.12,wetK*.8);')
      .replace('#include <normal_fragment_maps>', '#include <normal_fragment_maps>\nnormal=normalize(normal+(viewMatrix*vec4(bumpK.x,0.,bumpK.y,0.)).xyz);')
      .replace('#include <emissivemap_fragment>', `#include <emissivemap_fragment>\n{ vec3 V=normalize(cameraPosition-vW); float F=.05+.95*pow(1.-clamp(V.y,0.,1.),3.6); float d=length(cameraPosition-vW); totalEmissiveRadiance+=glowK;
 if(uMirOn>.5){ vec4 q=uMirM*vec4(vW,1.); vec2 u=q.xy/q.w+bumpK*vec2(.9,1.6)/(1.+d*.05); vec3 r=textureLod(uMir,u,lodK).rgb*.6+textureLod(uMir,u+vec2(0.,.006*lodK),lodK+1.3).rgb*.4; totalEmissiveRadiance+=min(r,vec3(9.))*F*wetK*2.0; } ${reflect} }`);
  }; return m;
}
