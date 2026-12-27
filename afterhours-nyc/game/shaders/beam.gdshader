shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled, cull_disabled;
// Light of dipped headlamps on the road, for traffic cars that have no real light at the moment.
global uniform float night; varying flat float on;
void vertex() { on = COLOR.r; vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0); v.xyz *= 0.997; POSITION = PROJECTION_MATRIX * v; }
void fragment() { vec2 p = vec2(UV.x * 2.0 - 1.0, UV.y); float w = 0.22 + 0.75 * p.y; float a = smoothstep(1.0, 0.0, abs(p.x) / w) * smoothstep(0.0, 0.10, p.y) * pow(1.0 - p.y, 1.6); ALBEDO = vec3(1.0, 0.93, 0.80) * a * 0.10 * night * on; }
