shader_type spatial;
// Lamp units. An emissive pattern of LEDs or a projector bowl sits behind a moulded plastic lens.
uniform int unit = 0;                // 0 LED tail lamp, 1 projector / fog lamp, 2 plain reflector (marker, reverse)
uniform vec3 color : source_color = vec3(1.0, 0.03, 0.015);
uniform vec3 plastic : source_color = vec3(0.30, 0.008, 0.008);
uniform float power = 0.0;
varying vec3 op; varying vec3 on; varying vec3 ov;
void vertex() { op = VERTEX; on = NORMAL; ov = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz - VERTEX; }
void fragment() {
	vec3 v = normalize(ov); vec2 p = op.xy; vec2 sh = v.xy / max(abs(v.z), 0.25) * 0.016; ALBEDO = plastic; METALLIC = 0.0; ROUGHNESS = 0.10; SPECULAR = 0.6; CLEARCOAT = 1.0; CLEARCOAT_ROUGHNESS = 0.02; vec3 e = vec3(0.0);
	if (unit == 0) {
		vec2 q = (p - sh) / vec2(0.021, 0.0215); vec2 f = fract(q) - 0.5; float fade = 1.0 - smoothstep(0.35, 0.9, fwidth(q.x)); float led = exp(-dot(f, f) * 16.0); float cell = smoothstep(0.50, 0.42, max(abs(f.x), abs(f.y))); float pat = mix(0.42, 0.10 + 1.7 * led + 0.16 * cell, fade);
		ALBEDO = plastic * mix(1.0, 0.45 + 0.9 * cell, fade); vec2 fl = abs(fract(p / 0.0052) - 0.5); NORMAL = normalize(NORMAL + vec3((fract(p / 0.0052) - 0.5) * 0.16 * fade, 0.0)); e = color * pat * power * 1.7 + color * vec3(1.0, 0.35, 0.25) * led * power * 0.9 * fade;
	} else if (unit == 1) {
		float f = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6); ALBEDO = plastic * (0.35 + 0.65 * f); METALLIC = 0.2; ROUGHNESS = 0.03; e = color * power * (0.25 + 1.6 * pow(f, 3.0)); float rim = 1.0 - smoothstep(0.15, 0.5, dot(NORMAL, VIEW)); e += vec3(0.25, 0.45, 1.0) * rim * power * 0.12;
	} else { vec2 q = (p - sh) / 0.0085; vec2 f = fract(q) - 0.5; float fade = 1.0 - smoothstep(0.35, 0.9, fwidth(q.x)); ALBEDO = plastic * mix(1.0, 0.6 + 1.4 * (0.5 - max(abs(f.x), abs(f.y))), fade); NORMAL = normalize(NORMAL + vec3(f * 0.35 * fade, 0.0)); e = color * power; }
	EMISSION = e;
}
