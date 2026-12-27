shader_type spatial;
// Any prop surface from the PBR library, projected from three sides so models need no UVs.
#include "res://game/shaders/pbr.gdshaderinc"
uniform int layer = 1;
uniform vec3 tint = vec3(0.3);       // linear average colour
uniform float tile = 1.0;
uniform float relief = 1.0;
uniform float contrast = 1.0;
uniform float metallic = 0.0;
uniform float roughness = -1.0;      // < 0: from the map
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform float wetness;
varying vec3 lp; varying vec3 ln; varying flat float rnd; varying vec3 ax; varying vec3 ay; varying vec3 az;
void vertex() { ax = MODELVIEW_NORMAL_MATRIX * vec3(1.0, 0.0, 0.0); ay = MODELVIEW_NORMAL_MATRIX * vec3(0.0, 1.0, 0.0); az = MODELVIEW_NORMAL_MATRIX * vec3(0.0, 0.0, 1.0); lp = VERTEX; ln = NORMAL; rnd = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.98, 78.23))) * 43758.5); }
void fragment() {
	vec3 a = abs(ln); vec2 uv; vec3 tu; vec3 tv; 
	if (a.y > a.x && a.y > a.z) { uv = lp.xz; tu = ax; tv = -az; }
	else if (a.x > a.z) { uv = vec2(lp.z, -lp.y); tu = az; tv = ay; }
	else { uv = vec2(lp.x, -lp.y); tu = ax; tv = ay; }
	vec2 st = pbr_scale[layer] / tile * (layer == BRICK ? vec2(1.0, 1.5) : vec2(1.0)); vec2 g = uv * st + rnd * 5.0; Surf s; vec3 p = vec3(g, float(layer)); vec2 dx = dFdx(lp.xz + lp.y) * st; vec2 dy = dFdy(lp.xz + lp.y) * st; // continuous derivatives: no seam where the projection switches
	vec3 o = textureGrad(pbr_orh, p, dx, dy).rgb; vec3 alb = textureGrad(pbr_albedo, p, dx, dy).rgb / pbr_mean[layer]; vec3 n = textureGrad(pbr_normal, p, dx, dy).xyz * 2.0 - 1.0; float grime = texture(noise_tex, (uv + rnd) / 1.9).r;
	ALBEDO = tint * mix(vec3(1.0), alb, contrast) * (0.72 + 0.5 * grime) * (1.0 - 0.35 * wetness); ROUGHNESS = mix(roughness < 0.0 ? o.g : roughness, 0.35, wetness * 0.6); METALLIC = metallic; AO = o.r; AO_LIGHT_AFFECT = 0.3;
	NORMAL = normalize(NORMAL + (normalize(tu) * n.x + normalize(tv) * n.y) * relief);
}
