shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled, cull_disabled;
// Cheap stand-in for streetlight illumination beyond the range of real lights.
uniform vec3 color : source_color = vec3(1.0, 0.72, 0.42);
global uniform float night;
global uniform float wetness;
void vertex() { vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0); v.xyz *= 0.997; POSITION = PROJECTION_MATRIX * v; }
void fragment() { float r = length(UV - 0.5) * 2.0; float d = length(VERTEX); ALBEDO = color * pow(max(0.0, 1.0 - r), 1.7) * 0.085 * night * smoothstep(70.0, 105.0, d) * mix(1.0, 0.65, wetness); }
