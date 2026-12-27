shader_type spatial;
render_mode cull_disabled;
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shingle_tex : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform float wetness;
varying flat vec4 id; varying flat float pitched;
void vertex() { id = COLOR * 255.0; pitched = UV2.x; }
float h1(float n) { return fract(sin(n * 91.3458) * 47453.5453); }
void fragment() {
	float s = h1(id.g + 3.0); vec4 nz = texture(noise_tex, UV / 6.0 + s); vec3 c; float r;
	if (pitched > 0.5) { vec4 t = texture(shingle_tex, UV / 0.9); vec3 a = s < 0.35 ? vec3(0.085, 0.085, 0.09) : s < 0.6 ? vec3(0.12, 0.095, 0.075) : s < 0.8 ? vec3(0.15, 0.145, 0.14) : vec3(0.10, 0.075, 0.065); c = a * (0.55 + 0.9 * t.b) * (0.5 + 0.5 * t.a) * (0.8 + 0.4 * nz.r); r = 0.92; }
	else { c = mix(vec3(0.10, 0.10, 0.105), vec3(0.24, 0.235, 0.22), step(0.6, s)) * (0.65 + 0.7 * nz.r); r = 0.9; }
	ALBEDO = c * (1.0 - 0.4 * wetness); ROUGHNESS = mix(r, 0.45, wetness * 0.8);
}
