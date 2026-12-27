shader_type sky;
// Overcast-to-clear suburban sky with city light pollution low in the west.
uniform vec3 zenith : source_color = vec3(0.02, 0.025, 0.04);
uniform vec3 horizon : source_color = vec3(0.07, 0.065, 0.065);
uniform vec3 ground : source_color = vec3(0.02, 0.02, 0.02);
uniform vec3 cloud_lit : source_color = vec3(0.10, 0.09, 0.085);
uniform vec3 cloud_dark : source_color = vec3(0.025, 0.027, 0.035);
uniform vec3 glow : source_color = vec3(0.30, 0.19, 0.11);
uniform float cloud_cover : hint_range(0, 1) = 0.6;
uniform float stars : hint_range(0, 1) = 0.0;
uniform float energy = 1.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
float h3(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
void sky() {
	vec3 d = EYEDIR; float y = max(d.y, 0.0);
	vec3 c = mix(horizon, zenith, pow(smoothstep(0.0, 0.75, y), 0.6));
	float west = pow(max(0.0, dot(normalize(vec3(d.x, 0.0, d.z)), normalize(vec3(-1.0, 0.0, 0.12)))), 3.0);
	float low = exp(-y * 7.0);
	c += glow * low * (0.28 + 0.72 * west);
	if (d.y > 0.0) {
		if (stars > 0.0) { vec3 q = floor(d * 190.0); float s = step(0.9983, h3(q)); vec3 f = fract(d * 190.0) - 0.5; c += s * smoothstep(0.35, 0.0, length(f)) * stars * 0.5 * smoothstep(0.05, 0.4, y) * vec3(0.9, 0.95, 1.0); }
		vec2 uv = d.xz / (y + 0.16); float n = texture(noise_tex, uv * 0.028 + 0.31).r * 0.62 + texture(noise_tex, uv * 0.075).g * 0.28 + texture(noise_tex, uv * 0.2 + 0.7).r * 0.10;
		float cl = smoothstep(1.0 - cloud_cover, 1.45 - cloud_cover, n + 0.24); vec3 lit = mix(cloud_dark, cloud_lit, smoothstep(0.35, 0.75, n)) + glow * low * (0.35 + 0.5 * west);
		c = mix(c, lit, cl * smoothstep(0.0, 0.10, y) * 0.92);
	} else c = mix(horizon + glow * (0.28 + 0.72 * west), ground, smoothstep(0.0, -0.12, d.y));
	if (LIGHT0_ENABLED) { float s = dot(d, LIGHT0_DIRECTION); c += LIGHT0_COLOR * LIGHT0_ENERGY * (smoothstep(0.99985, 0.99995, s) * 4.0 * (1.0 - cloud_cover) + pow(max(s, 0.0), 24.0) * 0.06 + pow(max(s, 0.0), 400.0) * 0.12 * (1.0 - cloud_cover)); }
	COLOR = c * energy;
}
