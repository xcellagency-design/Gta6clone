shader_type spatial;
render_mode cull_disabled;
// Fallen leaves: one leaf per quad, cut out by shape, coloured per leaf; they lift in the wake of a car.
uniform sampler2D leaf_tex : source_color, filter_linear_mipmap;
global uniform float clock_s; global uniform float wetness; global uniform vec4 wake;
varying flat vec3 tone;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; float r = fract(sin(dot(o.xz, vec2(12.98, 78.23)) + UV2.x * 91.0) * 43758.5); tone = r < 0.35 ? vec3(0.12, 0.068, 0.028) : r < 0.6 ? vec3(0.19, 0.115, 0.032) : r < 0.8 ? vec3(0.085, 0.052, 0.027) : vec3(0.15, 0.050, 0.020);
	float d = length(o.xz - wake.xz); float up = smoothstep(4.0, 1.0, d) * smoothstep(8.0, 30.0, wake.w) * (1.0 - 0.8 * wetness); VERTEX.y += up * (0.10 + 0.22 * r) * (0.6 + 0.4 * sin(clock_s * 19.0 + r * 40.0));
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0; float a = atan(p.x, p.y); float rad = 0.62 + 0.22 * cos(a * 5.0) + 0.10 * cos(a * 15.0); if (length(p) > rad * 0.95) discard; float vein = smoothstep(0.05, 0.0, abs(p.x)) + 0.5 * smoothstep(0.06, 0.0, abs(abs(p.x) - abs(fract(p.y * 2.5) - 0.5) * 0.9));
	ALBEDO = tone * (0.75 + 0.35 * vein) * (1.0 - 0.45 * wetness); ROUGHNESS = mix(0.8, 0.28, wetness); SPECULAR = 0.35; if (!FRONT_FACING) NORMAL = -NORMAL;
}
