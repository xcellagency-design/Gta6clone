shader_type spatial;
render_mode cull_back, depth_draw_never;
// Car glass: tint, sky reflections, and rain drops that slide back with speed.
uniform vec4 tint : source_color = vec4(0.012, 0.016, 0.018, 0.62);
uniform float speed = 0.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
global uniform float wetness; global uniform float rain; global uniform float clock_s;
varying vec3 op; varying vec3 ax; varying vec3 az;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { op = VERTEX; ax = MODELVIEW_NORMAL_MATRIX * vec3(1.0, 0.0, 0.0); az = MODELVIEW_NORMAL_MATRIX * vec3(0.0, -0.5, 0.86); }
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0); vec2 n = vec2(0.0); float drop = 0.0; float wet = max(rain, wetness * 0.35);
	if (wet > 0.05) for (int i = 0; i < 2; i++) {
		vec2 p = vec2(op.x, op.z - op.y * 0.6) / (0.019 - 0.007 * float(i)); p.y += float(i) * 3.7; float col = floor(p.x); p.y += rain * clock_s * step(0.72, h(vec2(col, 3.0))) * (1.5 + 5.0 * h(vec2(col, 1.0)) + speed * 0.35); vec2 c = floor(p); vec2 q = fract(p) - 0.5; float k = h(c + float(i) * 17.0); q -= (vec2(h(c + 2.0), h(c + 5.0)) - 0.5) * 0.45; float rad = 0.12 + 0.20 * k; float d = length(q) / rad; float m = smoothstep(1.0, 0.75, d) * step(1.0 - 0.62 * wet, h(c + 9.0)); n += q / rad * m; drop = max(drop, m);
	}
	NORMAL = normalize(NORMAL + (ax * n.x + az * n.y) * 0.55); ALBEDO = tint.rgb; ROUGHNESS = 0.02; SPECULAR = 0.85; float dust = 0.05 * texture(noise_tex, op.xz * 0.9).r; ALBEDO += dust * 0.25 * (1.0 - wetness); ALPHA = clamp(tint.a + 0.35 * f + 0.10 * drop + dust, 0.0, 0.97);
}
