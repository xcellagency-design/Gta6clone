shader_type spatial;
render_mode depth_draw_never, cull_disabled, specular_schlick_ggx, shadows_disabled;
// Rain striking the ground: a small crown that opens and drops back.
varying flat float phase;
void vertex() { phase = INSTANCE_CUSTOM.y; vec3 o = MODEL_MATRIX[3].xyz; vec3 r = INV_VIEW_MATRIX[0].xyz; float k = mix(0.4, 1.0, phase); vec3 w = o + r * VERTEX.x * k + vec3(0.0, VERTEX.y + 0.03, 0.0); VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz; }
void fragment() { vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y); float h = sin(phase * 3.1416); float wall = smoothstep(0.16, 0.0, abs(abs(p.x) - 0.25 - 0.55 * phase - p.y * 0.35)); float jag = 0.35 + 0.5 * h * (0.6 + 0.4 * sin(p.x * 21.0)); float a = wall * smoothstep(jag, jag * 0.3, p.y) + smoothstep(0.08, 0.0, length(p - vec2(0.12, h * 0.8))); ALBEDO = vec3(0.75, 0.8, 0.85); ROUGHNESS = 0.2; ALPHA = a * 0.38 * (1.0 - phase); }
