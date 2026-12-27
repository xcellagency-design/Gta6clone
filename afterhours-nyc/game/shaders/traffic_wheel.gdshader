shader_type spatial;
// Wheels of traffic cars. They are part of the car's mesh, so the vertex stage finds them by position
// and turns them. INSTANCE_CUSTOM: roll angle, steering angle, brake light, indicators.
uniform float axle = 1.41; uniform float radius = 0.33; uniform float inner = 0.64;
uniform vec3 color = vec3(0.02); uniform float rough = 0.8; uniform float metal = 0.0; uniform bool tread = false;
global uniform float wetness; varying vec3 op;
void vertex() {
	float za = VERTEX.z > 0.0 ? axle : -axle; vec3 q = VERTEX - vec3(0.0, radius, za); op = vec3(q.x, q.yz);
	if (abs(q.x) > inner && dot(q.yz, q.yz) < (radius + 0.006) * (radius + 0.006)) {
		float s = sin(INSTANCE_CUSTOM.x); float c = cos(INSTANCE_CUSTOM.x); q.yz = vec2(q.y * c - q.z * s, q.y * s + q.z * c); NORMAL.yz = vec2(NORMAL.y * c - NORMAL.z * s, NORMAL.y * s + NORMAL.z * c);
		if (za > 0.0) { float t = INSTANCE_CUSTOM.y; float px = sign(q.x) * (inner + 0.08); vec2 h = vec2(q.x - px, q.z); s = sin(t); c = cos(t); q.xz = vec2(px + h.x * c + h.y * s, -h.x * s + h.y * c); NORMAL.xz = vec2(NORMAL.x * c + NORMAL.z * s, -NORMAL.x * s + NORMAL.z * c); }
		VERTEX = q + vec3(0.0, radius, za);
	}
}
void fragment() { vec3 c = color; if (tread) { float r = length(op.yz); float a = atan(op.z, op.y); c *= 1.0 + 0.5 * step(0.5, fract(a * 9.0)) * step(radius - 0.02, r) + 0.6 * smoothstep(0.004, 0.002, abs(r - radius * 0.86)); } ALBEDO = c; ROUGHNESS = mix(rough, 0.35, wetness * 0.5); METALLIC = metal; }
