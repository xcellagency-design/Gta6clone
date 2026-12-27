shader_type spatial;
render_mode cull_disabled;
// Instrument cluster: printed dials come from an emissive map, needles are drawn live.
uniform sampler2D map : source_color, filter_linear_mipmap_anisotropic;
uniform float rpm = 0.0;   // 0-1 of the dial
uniform float speed = 0.0; // 0-1 of the dial
uniform float needles = 1.0;
uniform float power = 0.6;
float needle(vec2 uv, vec2 c, float v) { vec2 p = (uv - c) * vec2(2.857, 1.0); float a = radians(-130.0 + 260.0 * v); vec2 d = vec2(sin(a), -cos(a)); float t = dot(p, d); float s = abs(dot(p, vec2(d.y, -d.x))); return smoothstep(0.020, 0.010, s + max(0.0, t - 0.36) * 0.4) * step(-0.05, t) * step(t, 0.40) + smoothstep(0.06, 0.05, length(p)); }
void fragment() { vec3 m = texture(map, UV).rgb; vec3 c = m * power; if (needles > 0.5) { float n = clamp(needle(UV, vec2(0.215, 0.5), rpm) + needle(UV, vec2(0.785, 0.5), speed), 0.0, 1.0); c = mix(c, vec3(1.0, 0.22, 0.05) * power * 1.8, n); } ALBEDO = vec3(0.012); ROUGHNESS = 0.12; EMISSION = c; }
