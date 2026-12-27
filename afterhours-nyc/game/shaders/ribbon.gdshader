shader_type spatial;
render_mode depth_draw_never, cull_disabled, shadows_disabled;
// Trail3D ribbons. mode 0: tail-lamp light streak, additive look. mode 1: track a tyre clears in standing water.
uniform int mode = 0;
uniform vec3 color : source_color = vec3(1.0, 0.04, 0.02);
uniform float strength = 0.0;
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wp;
void vertex() {
	if (dot(CUSTOM0.xyz, CUSTOM0.xyz) > 0.0) { vec3 p = VERTEX - (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz; VERTEX += CUSTOM0.w * normalize(cross(p, CUSTOM0.xyz)); } // Trail3D's camera-facing layout
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	if (mode == 0) { float s = abs(UV.y * 2.0 - 1.0); float core = exp(-s * s * 7.0); ALBEDO = vec3(0.0); EMISSION = color * core * strength * 2.4 * COLOR.a; ALPHA = core * COLOR.a * min(strength, 1.0) * 0.45; ROUGHNESS = 1.0; SPECULAR = 0.0; }
	else { float s = abs(UV.y * 2.0 - 1.0); float n = texture(noise_tex, wp.xz / 1.3).g; float lip = smoothstep(0.55, 0.85, s) * smoothstep(1.0, 0.85, s); ALBEDO = mix(vec3(0.018), vec3(0.30, 0.32, 0.34), lip * n); ROUGHNESS = mix(0.62, 0.25, lip); SPECULAR = 0.4; ALPHA = strength * COLOR.a * smoothstep(1.0, 0.8, s) * mix(0.45, 0.8, lip * n); NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz); }
}
