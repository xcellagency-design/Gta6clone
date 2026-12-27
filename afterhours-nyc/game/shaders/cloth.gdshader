shader_type spatial;
render_mode cull_disabled;
// Shop awning: woven stripes of constant width whatever the length of the awning.
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform float wetness; global uniform float clock_s;
varying float along; varying flat float rnd; varying vec3 lp;
void vertex() { along = VERTEX.x * length(MODEL_MATRIX[0].xyz); rnd = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.98, 78.23))) * 43758.5); lp = VERTEX; VERTEX.z += sin(clock_s * 2.0 + along * 2.0) * 0.012 * smoothstep(-0.45, -0.65, VERTEX.y); }
void fragment() { float s = rnd < 0.5 ? smoothstep(-0.02, 0.02, abs(fract(along / 0.52) - 0.5) - 0.25) : 0.0; vec3 c = mix(COLOR.rgb, vec3(0.55, 0.53, 0.48), s); float n = texture(noise_tex, vec2(along, lp.z) / 1.7).r; c *= 0.65 + 0.6 * n; ALBEDO = c * (1.0 - 0.35 * wetness); ROUGHNESS = 0.9; SPECULAR = 0.2; BACKLIGHT = c * 0.35; if (!FRONT_FACING) NORMAL = -NORMAL; }
