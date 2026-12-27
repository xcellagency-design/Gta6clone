shader_type spatial;
render_mode cull_disabled;
// Instanced grass blades. Colour follows the lawn texture below them, so the fade-out is not seen.
#include "res://game/shaders/pbr.gdshaderinc"
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float reach = 34.0;
global uniform float clock_s; global uniform float wetness; global uniform vec4 wake;   // xyz car position, w speed
varying vec3 tone; varying float tip;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; float d = distance(o, INV_VIEW_MATRIX[3].xyz); float keep = 1.0 - smoothstep(reach * 0.55, reach, d + 6.0 * fract(o.x * 3.7 + o.z * 5.1));
	vec4 broad = textureLod(noise_tex, w.xz / 61.0, 0.0); vec4 mid = textureLod(noise_tex, w.xz / 11.0, 0.0); float dry = smoothstep(0.35, 0.72, broad.r * 0.6 + mid.g * 0.4); float bare = smoothstep(0.66, 0.80, mid.r * 0.65 + 0.24);
	keep *= 1.0 - bare; tip = UV.y; tone = pbr_mean[GRASS] * mix(vec3(1.0, 1.0, 1.55), vec3(1.70, 1.38, 1.75), dry) * mix(0.75, 1.45, UV.x) * mix(0.55, 1.45, UV.y);
	float g = sin(clock_s * 1.7 + o.x * 0.35 + o.z * 0.22) * 0.5 + sin(clock_s * 4.3 + o.x * 1.7) * 0.25; vec2 sway = vec2(0.020, 0.010) * g; vec2 away = w.xz - wake.xz; float push = smoothstep(4.5, 1.2, length(away)) * smoothstep(5.0, 30.0, wake.w); sway += normalize(away + 1e-3) * push * 0.07; w.xz += sway * UV.y * UV.y; w.y = mix(o.y - 0.02, w.y, keep) - push * 0.02 * UV.y;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}
void fragment() { ALBEDO = tone * (1.0 - 0.35 * wetness); ROUGHNESS = mix(0.75, 0.42, wetness); SPECULAR = 0.25; AO = mix(0.35, 1.0, tip); AO_LIGHT_AFFECT = 0.5; BACKLIGHT = tone * 0.7; if (!FRONT_FACING) NORMAL = -NORMAL; NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.7)); }
