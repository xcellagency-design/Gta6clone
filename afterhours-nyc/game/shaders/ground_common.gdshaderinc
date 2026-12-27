// One shader for every paved / planted surface; `kind` selects the material model.
// 0 road asphalt, 1 parking asphalt, 2 concrete walk, 3 kerb, 4 grass, 5 driveway, 6 marking, 7 water
#include "res://game/shaders/pbr.gdshaderinc"
uniform int kind = 0;
uniform vec3 mark_color : source_color = vec3(0.62, 0.62, 0.58);
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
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
	for (int i = 0; i < 3; i++) {
		vec2 q = p * (2.6 + float(i) * 1.7) + float(i) * 7.3; vec2 c = floor(q); float t = fract(clock_s * 1.4 + hash(c)); vec2 f = fract(q) - 0.5 - (vec2(hash(c + 3.1), hash(c + 8.7)) - 0.5) * 0.4;
		float d = length(f); float w = sin((d - t * 0.5) * 60.0) * smoothstep(0.08, 0.0, abs(d - t * 0.5)) * (1.0 - t); n += normalize(f + 1e-4) * w;
	}
	return n;
}

void fragment() {
	vec4 broad = texture(noise_tex, wp / 61.0); vec4 mid = texture(noise_tex, wp / 11.0); vec4 fine = texture(noise_tex, wp / 1.7);
	float dist = length(VERTEX); float near = 1.0 - smoothstep(9.0, 22.0, dist);
	vec3 up = normalize(NORMAL); vec3 vx = normalize((VIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz); vx = normalize(vx - up * dot(vx, up)); vec3 vz = cross(vx, up);
	vec3 rd = vec3(dot(-VIEW, vx), dot(-VIEW, vz), max(dot(VIEW, up), 0.02));
	Surf s; vec3 c; float pool = 0.0; float porous = 0.6; float bump = 1.0; float ao = 1.0; float rough; float spec = 0.5;
	if (kind <= 1 || kind == 6) {
		vec2 uv = wp / 1.35; if (detail > 1.5 && near > 0.01) uv = parallax(ASPHALT, uv, rd, 0.011 * near, 8);
		s = pbr_untiled(ASPHALT, uv, texture(noise_tex, wp / 37.0).r); c = s.albedo; rough = s.rough; porous = 0.75; bump = 1.15;
		float age = smoothstep(0.35, 0.75, broad.r); c *= mix(vec3(0.78, 0.79, 0.82), vec3(1.42, 1.39, 1.32), age);
		// utility cuts: rectangular patches of newer, smoother asphalt with a tar-sealed edge
		vec2 pc = floor(wp / vec2(7.3, 9.1)); vec2 pf = (fract(wp / vec2(7.3, 9.1)) - 0.5) * vec2(7.3, 9.1); vec2 ph = vec2(0.6 + 1.6 * hash(pc + 5.0), 0.5 + 2.2 * hash(pc + 9.0)); float ed = max(abs(pf.x) - ph.x, abs(pf.y) - ph.y) + (mid.g - 0.5) * 0.10;
		float has = step(0.84, hash(pc)); float patchy = has * smoothstep(0.02, -0.02, ed); c = mix(c, s.albedo * 0.68, patchy * 0.85); float seal = has * smoothstep(0.055, 0.03, abs(ed)); c = mix(c, vec3(0.020), seal * 0.8); rough = mix(rough, 0.55, seal);
		float cr = texture(noise_tex, wp / 17.0).b * smoothstep(0.42, 0.72, broad.g + (kind == 1 ? 0.18 : 0.0)) * (1.0 - patchy);
		float sealed = step(0.5, hash(floor(wp / 29.0))); c *= 1.0 - (0.55 + 0.25 * sealed) * cr; ao *= 1.0 - 0.4 * cr; rough = mix(rough, 0.5, cr * sealed); // some cracks are tarred, some open
		c *= 1.0 - 0.38 * smoothstep(0.62, 0.86, mid.r) * smoothstep(0.42, 0.70, fine.r); // oil and drips
		c *= 0.93 + 0.14 * texture(noise_tex, wp / 4.3).g; pool = smoothstep(0.50, 0.68, broad.r * 0.55 + mid.r * 0.45 - 0.25 * cr + 0.10 * (0.5 - s.height));
		if (kind == 6) {
			float worn = smoothstep(0.10, 0.45, mid.g * 0.55 + 0.55 * s.height + 0.10); worn = 0.35 + 0.65 * worn; worn *= 1.0 - 0.75 * cr; // paint survives on the stone tops, wears out of cracks
			c = mix(c, mark_color * (0.78 + 0.30 * fine.g), worn); rough = mix(rough, 0.58, worn); bump *= 1.0 - 0.35 * worn;
		}
	} else if (kind == 2 || kind == 3 || kind == 5) {
		s = pbr_untiled(CONCRETE, wp / 1.5, texture(noise_tex, wp / 29.0).r); c = s.albedo * (0.70 + 0.55 * broad.r); rough = s.rough;
		if (kind == 5 && hash(floor(wp / 23.0)) > 0.45) { s = pbr(ASPHALT, wp / 1.35); c = s.albedo * 1.05; rough = s.rough; }
		if (kind == 2) {
			vec2 q = wp / 1.52; vec2 g = abs(fract(q) - 0.5); vec2 w = fwidth(q); float fade = 1.0 - smoothstep(0.1, 0.6, max(w.x, w.y)); float j = max(smoothstep(0.486 - w.x, 0.496, g.x), smoothstep(0.486 - w.y, 0.496, g.y)) * fade;
			float slab = hash(floor(q + 0.5)); c *= 0.86 + 0.26 * slab; c *= 1.0 - 0.60 * j; ao *= 1.0 - 0.5 * j; c = mix(c, vec3(0.05, 0.06, 0.025), j * smoothstep(0.55, 0.75, mid.g) * 0.7); // weeds in some joints
			float gum = smoothstep(0.030, 0.018, length(fract(wp / 0.83) - 0.2 - 0.6 * vec2(hash(floor(wp / 0.83)), hash(floor(wp / 0.83) + 4.0)))) * step(0.62, hash(floor(wp / 0.83) + 9.0)); c *= 1.0 - 0.5 * gum * near;
		}
		c *= 1.0 - 0.34 * smoothstep(0.50, 0.85, mid.r); pool = smoothstep(0.58, 0.74, broad.g * 0.4 + mid.r * 0.6) * 0.7;
	} else if (kind == 4) {
		s = pbr_untiled(GRASS, wp / 1.6, texture(noise_tex, wp / 19.0).r); float dry = smoothstep(0.35, 0.72, broad.r * 0.6 + mid.g * 0.4); c = s.albedo * mix(vec3(1.0, 1.0, 1.55), vec3(1.70, 1.38, 1.75), dry); rough = s.rough;
		float bare = smoothstep(0.66, 0.80, mid.r * 0.65 + fine.r * 0.2 + 0.18 * s.height); Surf l = pbr(LITTER, wp / 1.1); c = mix(c, l.albedo * 1.5, bare); s.normal = mix(s.normal, l.normal, bare); porous = 0.4; bump = 1.3; spec = 0.25;
	} else {
		s = Surf(vec3(0.0), vec3(0.0, 0.0, 1.0), 1.0, 0.05, 0.5); vec2 n = texture(noise_tex, wp / 7.0 + clock_s * 0.012).rg - texture(noise_tex, wp / 5.0 - clock_s * 0.01).gr; n += (texture(noise_tex, wp / 1.9 - clock_s * 0.03).rg - 0.5) * 0.5; s.normal = vec3(n * 0.12, 1.0);
		c = vec3(0.010, 0.016, 0.018); rough = 0.05; porous = 0.0;
	}
	vec2 n = s.normal.xy * bump;
	if (kind != 7 && wetness > 0.001) {
		float film = wetness; float standing = pool * smoothstep(0.45, 1.0, wetness) * (kind == 4 ? 0.0 : 1.0); float damp = film * (0.75 + 0.5 * (0.5 - s.height));
		c *= mix(1.0, 0.56, clamp(damp, 0.0, 1.0) * porous); rough = mix(rough, kind == 4 ? 0.70 : 0.44 - 0.10 * (1.0 - s.height), film); rough = mix(rough, 0.035, standing); n *= mix(1.0, 0.55, film);
		n = mix(n, rain * ripple(wp) * 0.22 * near, standing); ao = mix(ao, 1.0, standing); c = mix(c, c * 0.7, standing);
	}
	n *= 1.0 - 0.6 * smoothstep(25.0, 90.0, dist);
	if (kind != 3) NORMAL = normalize(up * max(s.normal.z, 0.3) + vx * n.x - vz * n.y);
	else NORMAL = normalize(up + (vx * n.x + vz * n.y) * 0.5);
	ALBEDO = c; ROUGHNESS = rough; SPECULAR = spec; METALLIC = 0.0; AO = s.ao * ao; AO_LIGHT_AFFECT = 0.35;
	if (kind == 4) BACKLIGHT = c * 0.4;
#ifdef MARKING
	ALPHA = 0.98;  // blended pass: must not write depth, or screen-space reflections see a raised lip
#endif
}
