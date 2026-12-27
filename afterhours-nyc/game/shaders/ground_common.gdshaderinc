// One shader for every paved / planted surface; `kind` selects the material model.
// 0 road asphalt, 1 parking asphalt, 2 concrete walk, 3 kerb, 4 grass, 5 driveway, 6 marking, 7 water
uniform int kind = 0;
uniform vec3 mark_color : source_color = vec3(0.62, 0.62, 0.58);
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_tex : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform float wetness;
global uniform float rain;
global uniform float clock_s;
varying vec2 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
#ifdef MARKING
		// markings share the road surface: pull them a hair toward the eye instead of floating them
		vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		v.xyz *= 0.9985;
		POSITION = PROJECTION_MATRIX * v;
#endif
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

vec2 ripple(vec2 p) {
	vec2 n = vec2(0.0);
	for (int i = 0; i < 2; i++) {
		vec2 q = p * (3.1 + float(i) * 1.7) + float(i) * 7.3; vec2 c = floor(q); vec2 f = fract(q) - 0.5;
		float t = fract(clock_s * 1.4 + hash(c)); float d = length(f); float w = sin((d - t * 0.5) * 60.0) * smoothstep(0.08, 0.0, abs(d - t * 0.5)) * (1.0 - t);
		n += normalize(f + 1e-4) * w;
	}
	return n;
}

void fragment() {
	vec4 broad = texture(noise_tex, wp / 61.0);
	vec4 mid = texture(noise_tex, wp / 11.0);
	vec4 fine = texture(noise_tex, wp / 1.7);
	vec4 asp = texture(asphalt_tex, wp / 1.9);
	vec3 c; float rough; vec2 n = vec2(0.0); float porous = 0.6; float pool = 0.0;
	if (kind <= 1 || kind == 6) {
		float age = smoothstep(0.35, 0.75, broad.r);
		float patchy = step(0.80, hash(floor(wp / vec2(3.7, 5.3)))) * step(0.55, broad.g);
		c = mix(vec3(0.088, 0.089, 0.092), vec3(0.150, 0.147, 0.140), age) * (0.66 + 0.68 * asp.b);
		c = mix(c, vec3(0.060, 0.060, 0.063) * (0.7 + 0.6 * asp.b), patchy * 0.7);
		float cr = texture(noise_tex, wp / 17.0).b * smoothstep(0.42, 0.72, broad.g + (kind == 1 ? 0.18 : 0.0));
		c *= 1.0 - 0.55 * cr;
		c *= 1.0 - 0.32 * smoothstep(0.66, 0.86, mid.r) * smoothstep(0.5, 0.7, fine.r); // oil
		n = (asp.rg - 0.5) * vec2(0.85, 0.85); rough = 0.90 - 0.10 * asp.a; porous = 0.75;
		pool = smoothstep(0.50, 0.68, broad.r * 0.55 + mid.r * 0.45 - 0.25 * cr);
		if (kind == 6) {
			float worn = 0.62 + 0.38 * smoothstep(0.25, 0.55, mid.g * 0.5 + asp.b * 0.5); worn *= 1.0 - 0.45 * smoothstep(0.62, 0.80, broad.b);
			c = mix(c, mark_color * (0.75 + 0.35 * fine.g), worn); rough = mix(rough, 0.62, worn); n *= 1.0 - 0.5 * worn;
		}
	} else if (kind == 2 || kind == 3 || kind == 5) {
		c = vec3(0.30, 0.292, 0.275) * (0.72 + 0.36 * broad.r + 0.22 * fine.g);
		if (kind == 5) c = mix(c, vec3(0.085, 0.084, 0.082) * (0.7 + 0.6 * asp.b), step(0.45, hash(floor(wp / 23.0))));
		if (kind == 2) { vec2 g = abs(fract(wp / 1.52) - 0.5); vec2 w = fwidth(wp / 1.52); float j = max(smoothstep(0.488 - w.x, 0.496, g.x) * (1.0 - smoothstep(0.1, 0.6, w.x)), smoothstep(0.488 - w.y, 0.496, g.y) * (1.0 - smoothstep(0.1, 0.6, w.y))); c *= 1.0 - 0.45 * j; }
		c *= 1.0 - 0.30 * smoothstep(0.55, 0.85, mid.r); n = (fine.rg - 0.5) * 0.18; rough = 0.86; pool = smoothstep(0.58, 0.74, broad.g * 0.4 + mid.r * 0.6) * 0.7;
	} else if (kind == 4) {
		c = mix(vec3(0.052, 0.082, 0.024), vec3(0.120, 0.122, 0.046), smoothstep(0.3, 0.75, broad.r * 0.6 + mid.g * 0.4)) * (0.55 + 0.9 * fine.g);
		n = (fine.rg - 0.5) * 0.9; rough = 0.95; porous = 0.35;
	} else {
		c = vec3(0.010, 0.016, 0.018); rough = 0.06; n = (texture(noise_tex, wp / 7.0 + clock_s * 0.012).rg - texture(noise_tex, wp / 5.0 - clock_s * 0.01).gr) * 0.10; porous = 0.0;
	}
	if (kind != 7 && wetness > 0.001) {
		float film = wetness; float standing = pool * smoothstep(0.45, 1.0, wetness) * (kind == 4 ? 0.0 : 1.0);
		c *= mix(1.0, 0.62, film * porous);
		rough = mix(rough, kind == 4 ? 0.72 : 0.46 - 0.12 * asp.a, film); rough = mix(rough, 0.055, standing);
		n *= mix(1.0, 0.55, film); n = mix(n, rain * ripple(wp) * 0.22, standing);
	}
	vec3 wn = normalize(vec3(n.x, 1.0, n.y));
	vec3 up = normalize(NORMAL); vec3 vx = normalize((VIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz); vx = normalize(vx - up * dot(vx, up)); vec3 vz = cross(vx, up);
	if (kind != 3) NORMAL = normalize(up * wn.y + vx * wn.x + vz * wn.z);
	ALBEDO = c; ROUGHNESS = rough; SPECULAR = 0.5; METALLIC = 0.0;
#ifdef MARKING
	ALPHA = 0.98;  // blended pass: must not write depth, or screen-space reflections see a raised lip
#endif
}
