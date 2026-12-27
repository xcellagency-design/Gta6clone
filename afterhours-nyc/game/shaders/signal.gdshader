shader_type spatial;
// Signal lamps. `lamp` 0 red, 1 amber, 2 green. Phase from instance custom data, timing mirrors TrafficSignals.gd.
uniform int lamp = 0;
uniform vec3 color : source_color = vec3(1.0, 0.1, 0.05);
global uniform float clock_s;
varying flat float on;
void vertex() {
	float v = INSTANCE_CUSTOM.x; float grp = mod(v, 2.0); float off = floor(v / 2.0) * 3.7; float t = mod(clock_s + off + grp * 28.0, 56.0);
	int s = t < 23.0 ? 2 : (t < 26.5 ? 1 : 0); on = s == lamp ? 1.0 : 0.0;
}
void fragment() { ALBEDO = color * 0.08; ROUGHNESS = 0.35; EMISSION = color * on * 5.0; }
