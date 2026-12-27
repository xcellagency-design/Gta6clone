shader_type sky;
render_mode use_half_res_pass;
// Suburban sky: gradient, stars, city light pollution low in the west, a high cirrus sheet and a
// raymarched layer of volumetric clouds. Clouds are marched at half resolution for the screen, and
// with a few steps for the reflection cubemap (redrawn only when the weather changes).
uniform vec3 zenith : source_color = vec3(0.02, 0.025, 0.04);
uniform vec3 horizon : source_color = vec3(0.07, 0.065, 0.065);
uniform vec3 ground : source_color = vec3(0.02, 0.02, 0.02);
uniform vec3 cloud_lit : source_color = vec3(0.10, 0.09, 0.085);
uniform vec3 cloud_dark : source_color = vec3(0.025, 0.027, 0.035);
uniform vec3 glow : source_color = vec3(0.30, 0.19, 0.11);
uniform float cloud_cover : hint_range(0, 1) = 0.6;
uniform float stars : hint_range(0, 1) = 0.0;
uniform float energy = 1.0;
uniform float sun_gain = 1.0;
uniform int cloud_steps = 32;      // 0: no volumetric clouds, use the flat layer
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler3D cloud_vol : filter_linear, repeat_enable;
global uniform float clock_s;
const float BASE = 900.0; const float TOP = 2300.0; const float EARTH = 1.2e6;

float h3(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
float shell(float y, float h) { float b = EARTH * y; return -b + sqrt(b * b + 2.0 * EARTH * h + h * h); }

float density(vec3 p, bool fine) {
	float h = (p.y - BASE) / (TOP - BASE); if (h <= 0.0 || h >= 1.0) return 0.0;
	vec3 q = p + vec3(clock_s * 9.0, 0.0, clock_s * 3.5); float map = texture(noise_tex, q.xz / 21000.0).r * 0.65 + texture(noise_tex, q.zx / 7600.0 + 0.37).r * 0.35;
	float local = clamp(cloud_cover + (map - 0.5) * 1.25, 0.0, 1.0); float tall = mix(0.35, 1.0, smoothstep(0.35, 0.75, map));
	float prof = smoothstep(0.0, 0.10, h) * smoothstep(tall, tall * 0.35, h); vec4 n = textureLod(cloud_vol, q / 3400.0, 0.0);
	float d = clamp((n.r * 0.72 + n.g * 0.28 - (1.0 - local * 0.98)) / max(local, 0.05), 0.0, 1.0) * prof; if (d <= 0.0 || !fine) return d;
	vec4 e = textureLod(cloud_vol, q / 610.0 + vec3(0.0, clock_s * 0.004, 0.0), 0.0); float er = mix(e.a, 1.0 - e.b, 0.35 + 0.3 * h); return clamp(d - er * 0.34 * (1.0 - d), 0.0, 1.0);
}

// rgb = light scattered to the eye (premultiplied), a = how much sky still shows through
vec4 clouds(vec3 d, vec3 sun_dir, vec3 sun, int steps, float jitter, float west) {
	if (d.y < 0.012) return vec4(0.0, 0.0, 0.0, 1.0);
	float t0 = shell(d.y, BASE); float t1 = min(shell(d.y, TOP), t0 + 9000.0); float dt = (t1 - t0) / float(steps); float t = t0 + dt * jitter; float tr = 1.0; vec3 sc = vec3(0.0);
	float mu = dot(d, sun_dir); float hg = mix((1.0 - 0.42) / pow(1.36 - 1.2 * mu, 1.5) * 0.8, 0.36 / pow(1.09 + 0.6 * mu, 1.5), 0.35);
	for (int i = 0; i < steps; i++) {
		vec3 p = d * t; p.y = t * d.y + dot(p.xz, p.xz) / (2.0 * EARTH); float den = density(p, true);
		if (den > 0.002) {
			float h = clamp((p.y - BASE) / (TOP - BASE), 0.0, 1.0); float od = 0.0; float st = 70.0; vec3 lp = p;
			for (int j = 0; j < 5; j++) { lp += sun_dir * st; od += density(lp, j < 2) * st; st *= 1.75; }
			float ext = 0.0052; float beer = max(exp(-od * ext), 0.22 * exp(-od * ext * 0.24)); float powder = 1.0 - 0.7 * exp(-den * 9.0);
			vec3 amb = mix(cloud_dark, cloud_lit, 0.25 + 0.75 * h); vec3 l = amb * (0.55 + 0.45 * h) + sun * beer * hg * powder * 1.25 + glow * (1.0 - h) * (0.10 + 0.40 * west * exp(-d.y * 2.5));
			float a = exp(-den * ext * dt * 2.2); sc += tr * (1.0 - a) * l; tr *= a; if (tr < 0.02) { tr = 0.0; break; }
		}
		t += dt;
	}
	float fade = smoothstep(0.012, 0.10, d.y); return vec4(sc * fade, mix(1.0, tr, fade));
}

void sky() {
	vec3 d = EYEDIR; float y = max(d.y, 0.0); float west = pow(max(0.0, dot(normalize(vec3(d.x, 0.0, d.z) + 1e-5), normalize(vec3(-1.0, 0.0, 0.12)))), 3.0);
	vec3 sd = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.0, 1.0, 0.0); vec3 sun = LIGHT0_ENABLED ? LIGHT0_COLOR * LIGHT0_ENERGY * sun_gain : vec3(0.0); vec4 cl = vec4(0.0, 0.0, 0.0, 1.0);
	float ign = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
	if (AT_HALF_RES_PASS) { if (cloud_steps > 0) cl = clouds(d, sd, sun, cloud_steps, ign, west); COLOR = cl.rgb; ALPHA = cl.a; }
	else {
		vec3 c = mix(horizon, zenith, pow(smoothstep(0.0, 0.75, y), 0.6)); float low = exp(-y * 7.0); c += glow * low * (0.28 + 0.72 * west);
		if (d.y > 0.0) {
			if (stars > 0.0) { vec3 q = floor(d * 190.0); float s = step(0.9983, h3(q)); vec3 f = fract(d * 190.0) - 0.5; float m = h3(q + 7.0); c += s * smoothstep(0.35, 0.0, length(f)) * stars * (0.15 + 0.9 * m * m) * smoothstep(0.05, 0.4, y) * mix(vec3(1.0, 0.82, 0.65), vec3(0.75, 0.88, 1.0), h3(q + 3.0)); }
			vec2 uv = d.xz / (y + 0.10); float ci = texture(noise_tex, uv * vec2(0.012, 0.045) + clock_s * 2e-5).r * 0.75 + texture(noise_tex, uv * vec2(0.03, 0.07) + 0.3).g * 0.25; c = mix(c, c * 0.6 + cloud_lit * 0.55 + sun * 0.05, smoothstep(0.52, 0.85, ci) * 0.45 * smoothstep(0.02, 0.25, y)); // cirrus
			if (LIGHT0_ENABLED) { float s = max(dot(d, sd), 0.0); c += sun * (pow(s, 24.0) * 0.05 + pow(s, 420.0) * 0.18 + smoothstep(0.99988, 0.99994, s) * 14.0); }
			if (cloud_steps == 0) { float n = texture(noise_tex, uv * 0.028 + 0.31).r * 0.62 + texture(noise_tex, uv * 0.075).g * 0.38; float k = smoothstep(1.0 - cloud_cover, 1.45 - cloud_cover, n + 0.24) * smoothstep(0.0, 0.1, y) * 0.92; cl = vec4(mix(cloud_dark, cloud_lit, smoothstep(0.35, 0.75, n)) * k, 1.0 - k); }
			else if (AT_CUBEMAP_PASS) cl = clouds(d, sd, sun, 14, 0.5, west);
			else cl = HALF_RES_COLOR;
			c = c * cl.a + cl.rgb; vec3 haze = horizon + glow * (0.28 + 0.72 * west); c = mix(c, haze, 0.75 * exp(-y * 16.0)); // distance haze swallows the lowest clouds
		} else c = mix(horizon + glow * (0.28 + 0.72 * west), ground, smoothstep(0.0, -0.12, d.y));
		COLOR = c * energy;
	}
}
