shader_type spatial;
// Pressed hexagonal mesh over a dark cavity.
uniform float pitch = 0.021;
varying vec3 op; varying vec3 ov; varying vec3 oz;
void vertex() { op = VERTEX; ov = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz - VERTEX; oz = MODELVIEW_NORMAL_MATRIX * vec3(0.0, 0.0, 1.0); }
vec4 hexf(vec2 p) { const vec2 s = vec2(1.0, 1.7320508); vec4 c = floor(vec4(p, p - vec2(0.5, 1.0)) / s.xyxy) + 0.5; vec4 h = vec4(p - c.xy * s, p - (c.zw + 0.5) * s); return dot(h.xy, h.xy) < dot(h.zw, h.zw) ? vec4(h.xy, c.xy) : vec4(h.zw, c.zw + 0.5); }
float edge(vec2 p) { p = abs(p); return 0.5 - max(dot(p, vec2(0.5, 0.8660254)), p.x); }
void fragment() {
	vec3 v = normalize(ov); vec2 p = op.xy / pitch * vec2(0.62, 1.0); float w = fwidth(p.y); float fade = 1.0 - smoothstep(0.25, 0.8, w); vec2 h = hexf(p).xy; float e = edge(h); float bar = smoothstep(0.085 + w, 0.085 - w, e); float e2 = edge(hexf(p - v.xy / max(abs(v.z), 0.3) * 0.35).xy); float wall = smoothstep(0.10 + w, 0.10 - w, e2);
	float k = mix(0.30, bar, fade); ALBEDO = mix(vec3(0.002) + vec3(0.012) * wall, vec3(0.030), k); ROUGHNESS = mix(1.0, 0.38, k); SPECULAR = 0.5 * k; METALLIC = 0.0; AO = mix(0.15, 1.0, k); vec3 n = normalize(oz * sign(op.z + 0.001)); NORMAL = normalize(mix(NORMAL, n, 0.75) + vec3(normalize(h + 1e-4) * bar * 0.35 * fade, 0.0));
}
