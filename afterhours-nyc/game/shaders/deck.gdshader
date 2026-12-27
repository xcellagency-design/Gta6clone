shader_type spatial;
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform float wetness;
varying flat float top;
void vertex() { top = COLOR.r; }
void fragment() {
	vec4 a = texture(noise_tex, UV / 5.0); vec4 b = texture(noise_tex, UV / 0.8);
	vec3 c = top > 0.5 ? vec3(0.13, 0.12, 0.11) * (0.5 + b.g) : vec3(0.27, 0.262, 0.245) * (0.6 + 0.6 * a.r) * (1.0 - 0.35 * smoothstep(0.5, 0.8, texture(noise_tex, vec2(UV.x / 1.9, UV.y / 30.0)).g));
	ALBEDO = c * (1.0 - 0.3 * wetness); ROUGHNESS = mix(0.9, 0.6, wetness);
}
