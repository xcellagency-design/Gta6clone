#[compute]
#version 450
// Motion blur along each pixel's own screen velocity. The first pass writes the blurred image to a
// scratch texture, the second copies it back. A sample only counts when it is not in front of the
// pixel, unless that nearer thing is moving too, so the player's car stays sharp and does not smear
// into the road behind it.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(rgba16f, set = 0, binding = 0) uniform restrict writeonly image2D dest;
layout(set = 0, binding = 1) uniform sampler2D color_tex;
layout(set = 0, binding = 2) uniform sampler2D depth_tex;
layout(set = 0, binding = 3) uniform sampler2D velocity_tex;

layout(push_constant, std430) uniform Params {
	mat4 reproject;   // this frame's clip space -> last frame's clip space, camera only
	vec2 size;
	float shutter;    // share of the frame-to-frame movement that is exposed
	float max_len;    // longest streak, in UV height
	float samples;
	float copy;
	float near;
	float frame;
} p;

vec2 velocity(vec2 uv, float d) {
	vec2 v = textureLod(velocity_tex, uv, 0.0).xy;
	if (v.x > -0.99) return v;          // written by geometry
	vec4 c = p.reproject * vec4(uv * 2.0 - 1.0, d, 1.0); // sky and anything without a velocity
	return c.w > 0.0 ? c.xy / c.w * 0.5 + 0.5 - uv : vec2(0.0);
}

float dist(float d) { return p.near / max(d, 1e-6); } // reversed, infinite-style depth

void main() {
	ivec2 px = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(px, ivec2(p.size)))) return;
	vec2 uv = (vec2(px) + 0.5) / p.size;
	vec4 c = textureLod(color_tex, uv, 0.0);
	if (p.copy > 0.5) { imageStore(dest, px, c); return; }
	float d = textureLod(depth_tex, uv, 0.0).r;
	vec2 v = velocity(uv, d) * p.shutter;
	vec2 a = v * vec2(p.size.x / p.size.y, 1.0); float len = length(a);
	if (len > p.max_len) v *= p.max_len / len;
	if (length(v * p.size) < 0.75) { imageStore(dest, px, c); return; }
	float z = dist(d); vec3 sum = c.rgb; float w = 1.0; int n = int(p.samples);
	float jitter = fract(52.9829189 * fract(dot(vec2(px) + p.frame * 5.588238, vec2(0.06711056, 0.00583715)))) - 0.5;
	for (int i = 0; i < n; i++) {
		float t = (float(i) + 0.5 + jitter) / float(n) - 0.5;
		vec2 q = uv + v * t;
		if (any(lessThan(q, vec2(0.0))) || any(greaterThan(q, vec2(1.0)))) continue;
		float qd = textureLod(depth_tex, q, 0.0).r; float qz = dist(qd);
		float ok = 1.0;
		if (qz < z * 0.92 - 0.1) { vec2 qv = velocity(q, qd) * p.shutter; ok = smoothstep(0.35, 0.9, length(qv * p.size) / max(length(v * p.size), 1.0)); }
		vec3 s = min(textureLod(color_tex, q, 0.0).rgb, vec3(60.0)); // one hot pixel must not paint the whole streak
		sum += s * ok; w += ok;
	}
	imageStore(dest, px, vec4(sum / w, c.a));
}
