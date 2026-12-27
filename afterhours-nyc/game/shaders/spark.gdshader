shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Hot metal: a thin streak along +y that cools from white to red.
void fragment() { vec2 p = UV * 2.0 - 1.0; float s = exp(-p.x * p.x * 9.0) * smoothstep(1.0, 0.2, abs(p.y)); vec3 hot = mix(vec3(1.0, 0.16, 0.02), vec3(1.0, 0.72, 0.36), COLOR.a); ALBEDO = hot * s * COLOR.a * 7.0; ALPHA = s * COLOR.a; }
