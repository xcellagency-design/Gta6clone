shader_type spatial;
// Layered automotive paint: pigment + metallic flake under clear coat, with dirt and rain beads.
uniform vec3 base_color : source_color = vec3(0.30, 0.02, 0.025);
uniform vec3 pearl_color : source_color = vec3(0.35, 0.05, 0.10);
uniform float pearl : hint_range(0, 1) = 0.25;
uniform float flake : hint_range(0, 1) = 0.5;
uniform float finish : hint_range(0, 1) = 0.0; // 0 gloss, .5 satin, 1 matte
uniform float dirt : hint_range(0, 1) = 0.12;
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform float wetness;
varying vec3 op;
instance uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 0.0);
void vertex() { op = VERTEX; }
void fragment() {
	vec3 b = mix(base_color, tint.rgb, tint.a);
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2); vec2 uv = abs(NORMAL.y) > 0.6 ? op.xz : (abs(NORMAL.x) > 0.5 ? op.zy : op.xy);
	vec4 fl = texture(noise_tex, op.xz * 3.1 + op.y * 1.7); float spark = smoothstep(0.86, 1.0, fl.a) * flake;
	vec3 c = mix(b, pearl_color, f * pearl); c *= 1.0 + spark * 1.2; float d = dirt * smoothstep(0.75, 0.15, op.y) * smoothstep(0.35, 0.75, texture(noise_tex, op.zy * 0.7).r + 0.2);
	ALBEDO = mix(c, vec3(0.16, 0.145, 0.12), d); METALLIC = 0.55 * flake * (1.0 - d); ROUGHNESS = mix(mix(0.38, 0.62, finish), 0.85, d);
	CLEARCOAT = (1.0 - finish) * (1.0 - d); CLEARCOAT_ROUGHNESS = mix(0.03, 0.30, finish);
	if (wetness > 0.3) { vec4 bd = texture(noise_tex, op.xz * 2.3 + op.y * 2.1); float drop = smoothstep(0.62, 0.70, bd.g) * wetness; NORMAL = normalize(NORMAL + (vec3(bd.g, bd.r, 0.5) - 0.5) * drop * 0.35); }
}
