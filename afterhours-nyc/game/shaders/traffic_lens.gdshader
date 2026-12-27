shader_type spatial;
// Head and tail lamps of traffic cars, with brake light and indicators from INSTANCE_CUSTOM.
uniform bool tail = false; uniform float half_width = 0.9;
global uniform float night; global uniform float clock_s; varying vec3 op; varying flat vec2 sig;
void vertex() { op = VERTEX; sig = INSTANCE_CUSTOM.zw; }
void fragment() {
	vec2 q = op.xy / 0.016; vec2 f = fract(q) - 0.5; float fade = 1.0 - smoothstep(0.35, 0.9, fwidth(q.x)); vec3 plastic = tail ? vec3(0.055, 0.004, 0.004) : vec3(0.26, 0.28, 0.31); ALBEDO = plastic * mix(1.0, 0.6 + 1.4 * (0.5 - max(abs(f.x), abs(f.y))), fade); ROUGHNESS = 0.12; CLEARCOAT = 0.8; CLEARCOAT_ROUGHNESS = 0.03; NORMAL = normalize(NORMAL + vec3(f * 0.3 * fade, 0.0));
	float x = abs(op.x) / half_width; float right = step(op.x, 0.0); float outer = smoothstep(0.80, 0.83, x); vec3 e; float cell = 0.6 + 0.8 * exp(-dot(f, f) * 9.0);
	if (tail) e = vec3(1.0, 0.035, 0.015) * cell * (0.9 * night + 5.5 * sig.x); else e = vec3(1.0, 0.95, 0.86) * cell * mix(0.9, 15.0, night) * smoothstep(0.95, 0.75, x) * smoothstep(0.0, 0.6, dot(NORMAL, VIEW) + 0.2);
	bool on = sig.y > 1.5 || (sig.y > 0.5 && right > 0.5) || (sig.y < -0.5 && right < 0.5); if (on) { float b = step(0.45, fract(clock_s * 1.45)); e = mix(e, vec3(1.0, 0.38, 0.03) * 7.0 * b, outer); }
	EMISSION = e;
}
