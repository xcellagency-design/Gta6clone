shader_type spatial;
render_mode depth_draw_never;
// Rubber laid on the road: two dark edges, tread streaks between them, worn by the asphalt texture.
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform float wetness; varying vec2 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() { float x = abs(UV.x - 0.5) * 2.0; float edge = smoothstep(1.0, 0.86, x) * (0.55 + 0.45 * smoothstep(0.45, 0.80, x)); float rib = 0.75 + 0.25 * sin(UV.x * 44.0); float n = texture(noise_tex, wp / 0.9).r; ALBEDO = vec3(0.008); ROUGHNESS = mix(0.55, 0.2, wetness); SPECULAR = 0.35; ALPHA = COLOR.a * edge * rib * smoothstep(0.15, 0.6, n + 0.15); }
