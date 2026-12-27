shader_type spatial;
// Tyre: directional tread on the crown, raised ribs and marks on the sidewall, road dust, wet sheen.
uniform float radius = 0.325;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
global uniform float wetness;
varying vec3 op; varying vec3 ox;
void vertex() { op = VERTEX; ox = MODELVIEW_NORMAL_MATRIX * vec3(1.0, 0.0, 0.0); }
void fragment() {
	float r = length(op.yz); float a = atan(op.z, op.y) / 6.2831853; float crown = smoothstep(radius - 0.018, radius - 0.007, r); vec3 c = vec3(0.022, 0.022, 0.023); float ao = 1.0; vec3 n = NORMAL; float w = fwidth(op.x) + 1e-5;
	float tr = a * 62.0 + abs(op.x) * 26.0; float ft = abs(fract(tr) - 0.5); float wt = fwidth(tr); float block = smoothstep(0.40 + wt, 0.40 - wt, ft) * (1.0 - smoothstep(0.4, 1.0, wt)) + 0.8 * smoothstep(0.4, 1.0, wt); float cut = step(0.012, abs(op.x)) * step(abs(op.x), 0.095);
	float groove = 1.0 - (1.0 - block) * cut; ao = mix(1.0, 0.25 + 0.75 * groove, crown); c *= mix(1.0, 0.45 + 0.75 * groove, crown);
	float rib = smoothstep(0.0022, 0.0010, abs(fract((r - 0.24) / 0.021) - 0.5) * 0.021) ; float mark = step(0.52, fract(a * 4.0)) * step(0.5, texture(noise_tex, vec2(a * 9.0, 0.3)).a) * smoothstep(0.006, 0.004, abs(r - radius + 0.045)); c *= 1.0 + (rib * 0.5 + mark * 1.6) * (1.0 - crown);
	float dust = texture(noise_tex, op.yz * 1.7).r; ALBEDO = mix(c, vec3(0.075, 0.068, 0.058), 0.28 * dust * (1.0 - wetness)); ROUGHNESS = mix(mix(0.80, 0.92, crown), 0.32, wetness * 0.7); SPECULAR = 0.35; AO = ao; NORMAL = n;
}
