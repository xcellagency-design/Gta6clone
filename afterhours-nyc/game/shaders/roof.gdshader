shader_type spatial;
render_mode cull_disabled;
#include "res://game/shaders/pbr.gdshaderinc"
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform float wetness;
varying flat vec4 id; varying flat float pitched;
void vertex() { id = COLOR * 255.0; pitched = UV2.x; }
float h1(float n) { return fract(sin(n * 91.3458) * 47453.5453); }
// COLOR.ba holds a 5-6-5 sRGB colour measured from an aerial photo; zero means none is known.
vec3 measured(vec2 ba) { int k = int(ba.x + 0.5) * 256 + int(ba.y + 0.5); vec3 c = vec3(float(k >> 11), float((k >> 5) & 63), float(k & 31)) / vec3(31.0, 63.0, 31.0); return pow(c, vec3(2.2)); }
void fragment() {
	bool known = id.b + id.a > 0.5; vec3 seen = measured(id.ba);
	float s = h1(id.g + 3.0); vec4 nz = texture(noise_tex, UV / 6.0 + s); vec4 run = texture(noise_tex, vec2(UV.x / 2.1 + s, UV.y / 26.0)); Surf m; vec3 c; vec2 n;
	if (pitched > 0.5) {
		m = pbr(SHINGLE, UV * vec2(1.0, -1.0) + s * 3.0); vec3 t = s < 0.35 ? vec3(0.80, 0.82, 0.90) : s < 0.6 ? vec3(1.25, 0.95, 0.72) : s < 0.8 ? vec3(1.45, 1.40, 1.34) : vec3(1.05, 0.74, 0.64);
		c = (known ? seen * m.albedo / pbr_mean[SHINGLE] : m.albedo * t) * (0.75 + 0.5 * nz.r); c *= 1.0 - 0.30 * smoothstep(0.52, 0.75, run.g); // algae streaks run down the slope
		c = mix(c, vec3(0.055, 0.065, 0.030), 0.55 * smoothstep(0.66, 0.80, nz.r * 0.6 + nz.g * 0.4) * step(0.55, h1(s * 9.0)));
	} else { m = pbr(MEMBRANE, UV / 2.0 + s); c = (known ? seen * m.albedo / pbr_mean[MEMBRANE] : m.albedo * mix(vec3(0.45, 0.45, 0.47), vec3(1.1), step(0.6, s))) * (0.65 + 0.7 * nz.r); }
	vec3 tu = normalize(dFdx(VERTEX) * dFdy(UV.y) - dFdy(VERTEX) * dFdx(UV.y)); vec3 N = normalize(NORMAL); float det = dFdx(UV.x) * dFdy(UV.y) - dFdy(UV.x) * dFdx(UV.y); tu *= sign(det); tu = normalize(tu - N * dot(tu, N)); vec3 tv = cross(N, tu);
	n = m.normal.xy * (1.0 - smoothstep(20.0, 80.0, length(VERTEX))); NORMAL = normalize(N * m.normal.z + tu * n.x + tv * n.y);
	if (!FRONT_FACING) { c = vec3(0.46, 0.45, 0.43) * (0.8 + 0.3 * nz.r); NORMAL = N; m.rough = 0.6; }  // painted soffit and rake boards
	ALBEDO = c * (1.0 - 0.4 * wetness); ROUGHNESS = mix(m.rough, 0.42, wetness * 0.8); AO = m.ao; AO_LIGHT_AFFECT = 0.3; SPECULAR = 0.35;
}
