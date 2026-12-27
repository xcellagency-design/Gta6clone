shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
uniform sampler2D leaf_tex : source_color, filter_linear_mipmap;
global uniform float clock_s;
varying flat float hue;
void vertex() { vec3 o = MODEL_MATRIX[3].xyz; hue = fract(sin(dot(o.xz, vec2(12.98, 78.23))) * 43758.5); float s = sin(clock_s * 1.3 + o.x * 0.3 + VERTEX.y * 0.8) * 0.05 + sin(clock_s * 3.1 + VERTEX.x * 2.0) * 0.02; VERTEX.xz += s * smoothstep(1.5, 6.0, VERTEX.y); }
void fragment() {
	vec4 t = texture(leaf_tex, UV); if (t.a < 0.42) discard;
	vec3 tn = hue < 0.55 ? vec3(0.62, 0.70, 0.45) : hue < 0.75 ? vec3(1.15, 0.72, 0.28) : hue < 0.88 ? vec3(1.2, 0.45, 0.22) : vec3(0.95, 0.85, 0.35);
	ALBEDO = t.rgb * tn * 0.75; ROUGHNESS = 0.8; SPECULAR = 0.2; BACKLIGHT = vec3(0.10, 0.10, 0.04); if (!FRONT_FACING) NORMAL = -NORMAL;
}
// Same diffuse as the engine, but a street lamp a metre or two away is compressed: a crown is many
// shaded layers, and one bright card there glares.
void light() {
	vec3 e = LIGHT_COLOR * ATTENUATION;
	if (!LIGHT_IS_DIRECTIONAL) e /= 1.0 + max(e.r, max(e.g, e.b)) / 3.5;
	DIFFUSE_LIGHT += e / PI * (clamp(dot(NORMAL, LIGHT), 0.0, 1.0) + BACKLIGHT * clamp(-dot(NORMAL, LIGHT), 0.0, 1.0));
}
