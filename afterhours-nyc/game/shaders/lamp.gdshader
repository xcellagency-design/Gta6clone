shader_type spatial;
uniform vec3 color : source_color = vec3(1.0, 0.80, 0.58);
uniform float energy = 6.0;
global uniform float night;
void fragment() { ALBEDO = vec3(0.35); ROUGHNESS = 0.4; EMISSION = color * energy * night; }
