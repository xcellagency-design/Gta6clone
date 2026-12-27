shader_type spatial;
// Walls of every building. Style and wall-kind ids match tools/world_builder/buildings.py.
// UV = metres (along wall, above ground). UV2 = (wall length, wall height). COLOR = style, seed, floors, kind.
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brick_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sign_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool far_lod = false;
global uniform float wetness;
global uniform float night;
global uniform float clock_s;
varying flat vec4 id;
varying flat vec2 dim;

void vertex() { id = COLOR * 255.0; dim = UV2; }
float h1(float n) { return fract(sin(n * 91.3458) * 47453.5453); }
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float boxm(vec2 p, vec2 c, vec2 h, vec2 w) { vec2 d = abs(p - c) - h; vec2 a = 1.0 - smoothstep(-w, w, d); return a.x * a.y; }

vec3 house_tint(float s) {
	int k = int(s * 7.99);
	if (k == 0) return vec3(0.62, 0.61, 0.57); if (k == 1) return vec3(0.40, 0.45, 0.47); if (k == 2) return vec3(0.55, 0.50, 0.38); if (k == 3) return vec3(0.33, 0.39, 0.33);
	if (k == 4) return vec3(0.66, 0.65, 0.62); if (k == 5) return vec3(0.44, 0.36, 0.29); if (k == 6) return vec3(0.27, 0.30, 0.35); return vec3(0.58, 0.55, 0.50);
}

void fragment() {
	int style = int(id.r + 0.5); float seed = id.g / 255.0; float floors = max(1.0, floor(id.b + 0.5)); int wall = int(id.a + 0.5);
	vec2 p = UV; vec2 w = max(fwidth(p), vec2(0.0005)); float L = dim.x; float H = dim.y; float fh = H / floors;
	vec4 nz = texture(noise_tex, p / vec2(9.0, 7.0) + seed * 7.0); vec4 nf = texture(noise_tex, p / 1.3 + seed);
	vec3 c; float rough = 0.88; vec2 n = vec2(0.0); bool masonry = style == 1 || style == 3 || style == 5 || style == 8;
	bool house = style <= 2; float detail = 1.0 - smoothstep(0.02, 0.10, max(w.x, w.y));
	if (masonry) {
		vec4 b = texture(brick_tex, p / vec2(0.96, 0.64)); float t = h1(seed * 13.0);
		vec3 a = t < 0.4 ? vec3(0.27, 0.115, 0.075) : t < 0.65 ? vec3(0.33, 0.20, 0.13) : t < 0.85 ? vec3(0.21, 0.085, 0.065) : vec3(0.44, 0.38, 0.28);
		c = mix(vec3(0.33, 0.31, 0.28), a * (0.65 + 0.7 * b.b), b.a); n = (b.rg - 0.5) * detail; c = mix(a * 1.05, c, mix(0.55, 1.0, detail));
	} else if (style == 0 || style == 7) {
		c = house_tint(h1(seed * 31.0 + (style == 7 ? 2.0 : 0.0))); float r = fract(p.y / 0.115); float g = smoothstep(0.0, 0.16, r); c *= mix(1.0, mix(0.55, 1.0, g), detail); n.y = -(1.0 - r) * 0.22 * detail; rough = 0.62;
	} else if (style == 6) { c = mix(vec3(0.42, 0.43, 0.43), vec3(0.30, 0.34, 0.38), h1(seed * 5.0)); float r = fract(p.x / 0.3); n.x = (smoothstep(0.1, 0.2, r) - smoothstep(0.8, 0.9, r)) * 0.0 + sin(r * 6.2831) * 0.35 * detail; rough = 0.5; }
	else if (style == 9) { c = vec3(0.36, 0.35, 0.33); }
	else { c = mix(vec3(0.56, 0.52, 0.45), vec3(0.62, 0.60, 0.56), h1(seed * 3.0)) * (style == 4 ? 0.82 : 1.0); n = (nf.rg - 0.5) * 0.14 * detail; }
	// weathering: grime at the base and under the roof line, vertical run-off
	c *= 1.0 - 0.35 * smoothstep(0.9, 0.0, p.y) * (0.5 + nz.r); c *= 0.80 + 0.36 * nz.r; c *= 1.0 - 0.20 * smoothstep(0.5, 0.75, texture(noise_tex, vec2(p.x / 2.3 + seed, p.y / 40.0)).g) * smoothstep(0.0, H, p.y);
	if (house && p.y < 0.5) c = mix(vec3(0.30, 0.29, 0.27), c, smoothstep(0.42, 0.45, p.y));
	vec3 em = vec3(0.0); float metal = 0.0; float glass = 0.0;
	if (wall > 0 && p.y < H && p.y > 0.0) {
		float fl = min(floors - 1.0, floor(p.y / fh)); float ly = p.y - fl * fh;
		bool shopf = wall == 2 && fl < 0.5;
		if (style == 7) { if (wall == 3) { float dw = min(L * 0.40, 1.35); float m = boxm(p, vec2(L * 0.5, 1.08), vec2(dw, 1.08), w); vec3 d = vec3(0.60) * (0.8 + 0.2 * step(0.06, fract(p.y / 0.54))) ; c = mix(c, d, m); } }
		else if (shopf) {
			float bay = L / max(1.0, floor(L / 6.5 + 0.5)); float bi = floor(p.x / bay); float lx = p.x - bi * bay; float shop = floor(h2(vec2(seed * 255.0, bi)) * 32.0); float op = h2(vec2(seed * 91.0, bi + 3.0)); float late = step(op, mix(0.95, 0.34, night));
			float fascia = min(fh - 0.12, 3.5); float g = boxm(vec2(lx, ly), vec2(bay * 0.5, 0.45 + (fascia - 1.35) * 0.5), vec2(bay * 0.5 - 0.22, (fascia - 1.35) * 0.5), w);
			float mull = max(smoothstep(0.035 + w.x, 0.035 - w.x, abs(fract(lx / 1.5) - 0.5) * 1.5 - 0.0), 0.0); vec3 frame = vec3(0.10, 0.10, 0.105);
			vec3 inside = vec3(0.028, 0.03, 0.032); float stock = 0.0; vec3 goods = vec3(1.0);
			{ // shelves of stock behind the glass, or a plain counter interior
				float sh = 0.52; float row = floor(ly / sh); float fy = fract(ly / sh); float bw = 0.16 + 0.22 * h2(vec2(row, shop)); float it = floor(lx / bw); float hh = 0.45 + 0.45 * h2(vec2(it, row + shop * 3.0)); float item = step(fy, hh) * step(0.07, fract(lx / bw)); float shelf = step(0.93, fy); float a = h2(vec2(it * 1.7, row * 5.1 + shop));
				float shelves = step(0.35, h1(shop + 9.0)) * (1.0 - smoothstep(0.03, 0.12, w.x)); vec3 gc2 = 0.35 + 0.65 * cos(6.2831 * (a + vec3(0.0, 0.33, 0.62))); goods = mix(vec3(0.62), mix(vec3(0.42), mix(vec3(0.66, 0.64, 0.60), gc2, 0.20), item), shelves); stock = mix(0.42 + 0.25 * smoothstep(0.4, 2.6, ly), 0.16 + 0.5 * item + 0.3 * shelf, shelves) * step(ly, 2.55) + step(2.55, ly) * 0.8;
			} vec3 lampc = mix(vec3(1.0, 0.93, 0.80), vec3(0.82, 0.92, 1.0), step(0.6, h1(shop + 2.0)));
			float shut = (1.0 - late) * step(0.35, op) * night; vec3 shutter = vec3(0.24, 0.24, 0.235) * (0.7 + 0.45 * step(0.25, fract(ly / 0.11))) * (0.7 + 0.5 * nz.g);
			c = mix(c, mix(mix(inside, shutter, step(0.5, shut)), frame, mull), g); glass = g * (1.0 - mull) * (1.0 - step(0.5, shut)); rough = mix(rough, 0.07, glass);
			em += glass * late * lampc * goods * stock * mix(0.4, 1.0, smoothstep(0.3, 2.0, ly)) * mix(0.05, 1.25, night);
			vec2 su = vec2((lx - 0.35) / (bay - 0.7), 1.0 - (ly - fascia + 0.80) / 0.72);
			if (su.x > 0.0 && su.x < 1.0 && su.y > 0.0 && su.y < 1.0 && !far_lod) { float asp = (bay - 0.7) / 0.72 / 4.0; vec2 q = vec2(clamp((su.x - 0.5) * max(1.0, asp) + 0.5, 0.004, 0.996), su.y); vec3 s = textureGrad(sign_tex, (vec2(mod(shop, 4.0), floor(shop / 4.0)) + q) / vec2(4.0, 8.0), dFdx(UV) * vec2(0.25 / bay, 0.17), dFdy(UV) * vec2(0.25 / bay, 0.17)).rgb; c = s * 0.8; rough = 0.45; em += s * mix(0.0, late > 0.5 ? 1.15 : 0.12, night); }
		} else {
			float pitch = style == 9 ? 1.6 : style == 6 ? 7.0 : house ? 2.7 : 2.5; float cols = max(1.0, floor((L - 0.7) / pitch)); float cw = (L - 0.5) / cols; float ci = floor((p.x - 0.25) / cw); float lx = p.x - 0.25 - ci * cw;
			vec2 hs = style == 9 ? vec2(cw * 0.47, fh * 0.34) : style == 5 ? vec2(0.95, 0.95) : style == 6 ? vec2(1.1, 0.4) : house ? vec2(0.44, 0.66) : vec2(0.52, 0.78); hs.x = min(hs.x, cw * 0.42); hs.y = min(hs.y, fh * 0.36);
			float r = h2(vec2(ci + seed * 200.0, fl * 7.0 + L)); bool has = L > 1.7 && !(style == 6 && fl < floors - 1.0) && (!house || r > 0.13); bool door = wall == 3 && fl < 0.5 && ci == floor(cols * 0.5);
			vec2 ctr = vec2(cw * 0.5, fh * 0.56); vec2 q = vec2(lx, ly);
			if (door) { float o = boxm(q, vec2(cw * 0.5, 1.16), vec2(0.62, 1.16), w); float d = boxm(q, vec2(cw * 0.5, 1.10), vec2(0.47, 1.10), w); vec3 dc = 0.5 * house_tint(h1(seed * 77.0)) + (h1(seed * 9.0) > 0.6 ? vec3(0.12, 0.0, 0.0) : vec3(0.0)); c = mix(c, vec3(0.60, 0.59, 0.56), o); c = mix(c, dc, d); float pl = boxm(q, vec2(cw * 0.5 + 0.95, 2.05), vec2(0.07, 0.12), w); em += pl * vec3(1.0, 0.75, 0.45) * 5.0 * night * step(0.35, h1(seed * 41.0)); }
			else if (has) {
				float o = boxm(q, ctr, hs + 0.085, w); float g = boxm(q, ctr, hs - 0.02, w); float bar = max(smoothstep(0.022 + w.y, 0.022, abs(q.y - ctr.y)), style == 5 || style == 6 ? smoothstep(0.02 + w.x, 0.02, abs(q.x - ctr.x)) : 0.0); g *= 1.0 - bar;
				vec3 trim = masonry ? vec3(0.44, 0.42, 0.38) : vec3(0.66, 0.65, 0.62); c = mix(c, style == 9 ? vec3(0.12) : trim, o);
				float blind = step(0.45, h1(r * 31.0)) * step(ctr.y + hs.y - 2.0 * hs.y * h1(r * 57.0), q.y); vec3 gc = mix(vec3(0.018, 0.022, 0.026), vec3(0.40, 0.38, 0.33), blind * 0.6); c = mix(c, gc, g); glass = g; rough = mix(rough, 0.08, g);
				// deterministic occupancy: later at night fewer windows stay lit
				float lit = step(r, mix(0.10, style == 9 ? 0.16 : style == 5 || style == 6 ? 0.05 : 0.20, 1.0)); float tv = step(0.86, h1(r * 91.0)); vec3 lc = mix(mix(vec3(1.0, 0.70, 0.38), vec3(1.0, 0.86, 0.66), h1(r * 17.0)), vec3(0.45, 0.62, 1.0) * (0.75 + 0.25 * sin(clock_s * 7.0 + r * 60.0)), tv);
				em += g * lit * lc * mix(1.0, 0.55, blind) * mix(0.0, 0.9, night) * (0.55 + 0.45 * smoothstep(-hs.y, hs.y, q.y - ctr.y));
				if (style == 8 || style == 3) { float ac = boxm(q, ctr - vec2(0.0, hs.y - 0.17), vec2(0.30, 0.19), w) * step(0.72, h1(r * 71.0)); c = mix(c, vec3(0.45, 0.44, 0.42) * (0.5 + 0.5 * step(0.4, fract(q.y / 0.045))), ac); em *= 1.0 - ac; rough = mix(rough, 0.6, ac); glass *= 1.0 - ac; }
			}
		}
	}
	if (!house && style != 7 && p.y > H - 0.02) c = mix(c, vec3(0.36, 0.35, 0.33), 0.8);
	c *= 1.0 - 0.28 * wetness * (1.0 - glass); rough = mix(rough, rough * 0.72, wetness);
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz); vec3 tx = normalize(cross(up, NORMAL)); if (glass < 0.5) NORMAL = normalize(NORMAL + tx * n.x * 0.9 + up * n.y * 0.9);
	ALBEDO = c; ROUGHNESS = rough; METALLIC = metal; SPECULAR = mix(0.4, 0.65, glass); EMISSION = em;
}
