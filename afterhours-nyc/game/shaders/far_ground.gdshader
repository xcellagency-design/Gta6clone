shader_type spatial;
// Whole-area ground skin: shows beyond the streamed cells and under any cell that is late.
uniform sampler2D map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 rect;
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform float wetness;
varying vec2 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() {
	vec3 c = texture(map, (wp - rect.xy) / rect.zw).rgb; vec4 n = texture(noise_tex, wp / 23.0);
	ALBEDO = c * c * (0.75 + 0.5 * n.r) * mix(1.0, 0.6, wetness); ROUGHNESS = mix(0.92, 0.55, wetness); SPECULAR = 0.35;
}
