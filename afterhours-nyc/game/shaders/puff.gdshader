shader_type spatial;
render_mode depth_draw_never, cull_disabled, specular_disabled, shadows_disabled;
// Lit smoke and mist. An 8x8 flipbook holds the shape: RG normal, B density detail, A coverage.
uniform sampler2D sheet : filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec4 tint : source_color = vec4(0.7, 0.7, 0.72, 0.4);
uniform float frames = 64.0;
uniform float soft = 0.6;
varying flat float phase; varying vec2 r0; varying float fadein;
void vertex() {
	float a = INSTANCE_CUSTOM.x; float c = cos(a); float s = sin(a); r0 = vec2(c, s); phase = INSTANCE_CUSTOM.y; float k = length(MODEL_MATRIX[0].xyz);
	vec2 q = mat2(vec2(c, s), vec2(-s, c)) * VERTEX.xy * k; vec3 w = MODEL_MATRIX[3].xyz + INV_VIEW_MATRIX[0].xyz * q.x + INV_VIEW_MATRIX[1].xyz * q.y; fadein = smoothstep(0.6, 2.2, distance(w, INV_VIEW_MATRIX[3].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0)); VERTEX = w; NORMAL = INV_VIEW_MATRIX[2].xyz;
}
void fragment() {
	float f = clamp(phase, 0.0, 0.999) * (frames - 1.0); float i = floor(f); vec2 uv = clamp(UV, 0.01, 0.99); vec4 a = texture(sheet, (vec2(mod(i, 8.0), floor(i / 8.0)) + uv) / 8.0); i += 1.0; vec4 b = texture(sheet, (vec2(mod(i, 8.0), floor(i / 8.0)) + uv) / 8.0); vec4 t = mix(a, b, fract(f));
	vec2 n = t.xy * 2.0 - 1.0; n = vec2(n.x * r0.x - n.y * r0.y, n.x * r0.y + n.y * r0.x); NORMAL = normalize(vec3(n, 0.55)); float z = texture(depth_tex, SCREEN_UV).r; vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0); float gap = -v.z / v.w + VERTEX.z;
	ALBEDO = tint.rgb * COLOR.rgb * mix(0.55, 1.1, t.b); ALPHA = clamp(t.a * tint.a * COLOR.a * smoothstep(0.0, soft, gap) * fadein, 0.0, 1.0); ROUGHNESS = 1.0; BACKLIGHT = tint.rgb * 0.55;
}
