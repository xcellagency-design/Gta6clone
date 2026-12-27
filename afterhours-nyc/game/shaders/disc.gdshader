shader_type spatial;
// Vented brake disc: turned finish, cross-drilled holes, dull red when hot.
uniform float heat = 0.0;
varying vec3 op;
void vertex() { op = VERTEX; }
void fragment() {
	float r = length(op.yz); float a = atan(op.z, op.y); float s = a * 9.0 / 6.2831853; vec2 q = vec2((fract(s + (r - 0.115) * 7.0) - 0.5) * 6.2831853 / 9.0 * r, 0.0); float row = (r - 0.092) / 0.019; q.y = (fract(row) - 0.5) * 0.019; q.x = (fract(s * 2.0 + floor(row) * 0.33) - 0.5) * 6.2831853 / 18.0 * r; float hole = smoothstep(0.0052, 0.0040, length(q)) * step(0.088, r) * step(r, 0.155);
	float turn = 0.88 + 0.12 * sin(r * 2600.0) * (1.0 - smoothstep(0.0005, 0.002, fwidth(r))); ALBEDO = mix(vec3(0.42, 0.41, 0.40) * turn, vec3(0.01), hole); METALLIC = 1.0 - hole; ROUGHNESS = mix(0.32, 0.9, hole); ANISOTROPY = 0.6; float swept = smoothstep(0.085, 0.10, r); EMISSION = vec3(1.0, 0.16, 0.02) * heat * heat * 2.4 * swept * (1.0 - hole);
}
