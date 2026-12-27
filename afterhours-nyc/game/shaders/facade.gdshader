shader_type spatial;
// Walls of every building. Style and wall-kind ids match tools/world_builder/buildings.py.
// UV = metres (along wall, above ground). UV2 = (wall length, wall height). COLOR = style, seed, floors, kind (4 + n: shopfront with sign n).
// Windows are recessed: the view ray is followed to a glass plane behind the wall face, then on into a
// box-shaped room whose back wall comes from the emissive interior map (interior mapping).
#include "res://game/shaders/pbr.gdshaderinc"
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sign_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D room_tex : source_color, filter_linear_mipmap, repeat_disable;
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
	if (k == 0) return vec3(0.68, 0.67, 0.62); if (k == 1) return vec3(0.40, 0.46, 0.49); if (k == 2) return vec3(0.58, 0.52, 0.38); if (k == 3) return vec3(0.31, 0.38, 0.31);
	if (k == 4) return vec3(0.72, 0.71, 0.68); if (k == 5) return vec3(0.44, 0.35, 0.27); if (k == 6) return vec3(0.24, 0.28, 0.34); return vec3(0.60, 0.57, 0.51);
}

// Light leaving a room towards the viewer. q: where the ray crosses the glass, in metres from the room's
// lower-left corner; size: width, height, depth; rd: view ray (x right, y up, z inwards).
vec3 room(vec2 q, vec3 size, vec3 rd, float cell, float lod) {
	rd.x = abs(rd.x) < 1e-3 ? 1e-3 : rd.x; rd.y = abs(rd.y) < 1e-3 ? 1e-3 : rd.y; rd.z = max(rd.z, 1e-3);
	float tx = ((rd.x > 0.0 ? size.x : 0.0) - q.x) / rd.x; float ty = ((rd.y > 0.0 ? size.y : 0.0) - q.y) / rd.y; float tz = size.z / rd.z;
	float t = min(min(tx, ty), tz); vec3 h = vec3(q, 0.0) + rd * t; vec2 uv = clamp(vec2(h.x / size.x, 1.0 - h.y / size.y), 0.01, 0.99); vec2 org = vec2(mod(cell, 4.0), floor(cell / 4.0)); bool shop = cell >= 8.0;
	vec3 c;
	if (t == tz) c = textureLod(room_tex, (org + uv) * 0.25, lod).rgb;
	else if (t == tx) c = textureLod(room_tex, (org + vec2(rd.x > 0.0 ? 0.97 : 0.03, uv.y)) * 0.25, lod + 1.0).rgb * (shop ? 0.8 : 0.75); // side walls take the colours at the edge of the back wall
	else if (rd.y > 0.0) c = shop ? vec3(0.62, 0.64, 0.62) + 1.6 * smoothstep(0.12, 0.06, abs(fract(h.x / 1.8) - 0.5)) * step(0.25, fract(h.z / 1.4)) : vec3(0.36, 0.33, 0.28);
	else c = shop ? vec3(0.34, 0.33, 0.31) * (0.8 + 0.4 * step(0.5, fract(floor(h.x / 0.5) * 0.5 + floor(h.z / 0.5) * 0.5) * 2.0)) : vec3(0.16, 0.10, 0.065);
	return c * mix(1.0, 0.72, h.z / size.z);
}

void fragment() {
	int style = int(id.r + 0.5); float seed = id.g / 255.0; float floors = max(1.0, floor(id.b + 0.5)); int wall = int(id.a + 0.5); int tenant = wall - 4; if (tenant >= 0) wall = 2;
	vec2 p = UV; vec2 w = max(fwidth(p), vec2(0.0005)); float L = dim.x; float H = dim.y; float fh = H / floors; float px = max(w.x, w.y);
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz); vec3 N = normalize(NORMAL); vec3 tx = normalize(cross(up, N)); vec3 rd = vec3(dot(-VIEW, tx), dot(-VIEW, up), max(dot(VIEW, N), 0.04));
	vec4 nz = texture(noise_tex, p / vec2(9.0, 7.0) + seed * 7.0); bool house = style <= 2; bool masonry = style == 1 || style == 3 || style == 5 || style == 8; float fine = 1.0 - smoothstep(0.02, 0.10, px);
	vec2 sh = vec2(h1(seed * 3.0), h1(seed * 5.0)) * 7.0; Surf s; vec3 c; float relief = 1.0; float metal = 0.0; vec2 flip = vec2(1.0, -1.0);
	if (masonry) {
		vec2 uv = p * flip / vec2(0.96, 0.64) + floor(sh); if (detail > 0.5 && px < 0.012) uv = parallax(BRICK, uv, rd * vec3(1.0, -1.5, 1.0), 0.012, detail > 1.5 ? 12 : 6);
		s = pbr(BRICK, uv); float t = h1(seed * 13.0); c = s.albedo * (t < 0.4 ? vec3(1.0) : t < 0.65 ? vec3(1.22, 1.38, 1.40) : t < 0.85 ? vec3(0.76, 0.72, 0.82) : vec3(1.55, 2.35, 2.75)); relief = 1.2;
	} else if (style == 0 || style == 7) { s = pbr(SIDING, p * flip / 0.92 + vec2(sh.x, 0.0)); c = house_tint(h1(seed * 31.0 + (style == 7 ? 2.0 : 0.0))) * s.albedo / pbr_mean[SIDING]; }
	else if (style == 6) { s = pbr(METAL, p * flip / vec2(3.0, 2.4) + sh); c = s.albedo * mix(vec3(1.0), vec3(0.72, 0.84, 0.95), h1(seed * 5.0)); metal = 0.35; }
	else if (style == 9) { s = pbr(CONCRETE, p * flip / 1.5 + sh); c = s.albedo * 1.1; vec2 pj = abs(fract(p / vec2(3.2, fh)) - 0.5) * vec2(3.2, fh); float j = max(smoothstep(1.585, 1.595, pj.x), smoothstep(fh * 0.5 - 0.015, fh * 0.5 - 0.005, pj.y)) * fine; c *= 1.0 - 0.6 * j; }
	else { relief = 0.45; s = pbr(STUCCO, p * flip / 1.4 + sh); c = s.albedo * mix(vec3(1.08, 1.0, 0.86), vec3(1.14, 1.12, 1.06), h1(seed * 3.0)) * (style == 4 ? 0.82 : 1.0); }
	float rough = s.rough; float ao = s.ao;
	// weathering: splash-back at the base, run-off below the roof line and sills, soot in the recesses
	c *= 1.0 - 0.42 * smoothstep(0.9, 0.0, p.y) * (0.4 + nz.r); c *= 0.78 + 0.40 * nz.r; float run = smoothstep(0.50, 0.75, texture(noise_tex, vec2(p.x / 2.3 + seed, p.y / 40.0)).g); c *= 1.0 - 0.26 * run * smoothstep(0.0, H, p.y);
	c = mix(c, c * vec3(0.80, 0.92, 0.72), 0.5 * smoothstep(0.58, 0.75, nz.g) * smoothstep(1.6, 0.1, p.y)); // green bloom low down
	if (house && p.y < 0.5) { Surf f = pbr(CONCRETE, p * flip / 1.5 + sh); float k = smoothstep(0.45, 0.42, p.y); c = mix(c, f.albedo * 0.85, k); s.normal = mix(s.normal, f.normal, k); rough = mix(rough, f.rough, k); }
	if (house && style != 7 && L > 2.0) { float cb = smoothstep(0.09 + w.x, 0.09, min(p.x, L - p.x)) * step(0.5, p.y); c = mix(c, vec3(0.68, 0.67, 0.64) * (masonry ? 0.0 : 1.0) + (masonry ? c : vec3(0.0)), cb); } // corner boards
	vec3 em = vec3(0.0); float glass = 0.0; vec2 nn = s.normal.xy * relief * fine;
	if (wall > 0 && p.y < H && p.y > 0.0) {
		float fl = min(floors - 1.0, floor(p.y / fh)); float ly = p.y - fl * fh; bool shopf = wall == 2 && fl < 0.5;
		if (style == 7) { if (wall == 3) { // garage door: four panel rows with pressed panels
			vec2 dh = vec2(min(L * 0.40, 1.35), 1.08); vec2 dc = vec2(L * 0.5, 1.08); float fr = boxm(p, dc, dh + 0.10, w); float m = boxm(p, dc, dh, w); c = mix(c, vec3(0.62), fr); vec2 q = (p - dc + dh) / vec2(dh.x * 0.5, 0.54); vec2 e = abs(fract(q) - 0.5); float press = smoothstep(0.40, 0.36, max(e.x, e.y * 1.05)); float gap = smoothstep(0.47, 0.49, e.y);
			c = mix(c, vec3(0.60, 0.59, 0.56) * (0.88 + 0.12 * press) * (1.0 - 0.6 * gap), m); nn = mix(nn, vec2(0.0), fr); ao = mix(ao, 1.0 - 0.5 * gap, m); rough = mix(rough, 0.55, m); } }
		else if (shopf) {
			float bay = L / max(1.0, floor(L / 6.5 + 0.5)); float bi = floor(p.x / bay); float lx = p.x - bi * bay; float shop = tenant >= 0 ? float(tenant) : floor(h2(vec2(seed * 255.0, bi)) * 64.0); float op = h2(vec2(seed * 91.0, bi + 3.0 + float(max(tenant, 0)))); float late = step(op, mix(0.95, 0.34, night));
			float fascia = min(fh - 0.12, 3.5); vec2 gc = vec2(bay * 0.5, 0.45 + (fascia - 1.35) * 0.5); vec2 gh = vec2(bay * 0.5 - 0.22, (fascia - 1.35) * 0.5); vec2 lp = vec2(lx, ly); float open = boxm(lp, gc, gh, w); float shut = (1.0 - late) * step(0.35, op) * night;
			vec2 q = lp + rd.xy / rd.z * 0.09; float in_ = boxm(q, gc, gh, w); float mull = clamp(max(smoothstep(0.030 + w.x, 0.030, abs(fract(q.x / 1.5) - 0.5) * 1.5), smoothstep(0.03 + w.y, 0.03, abs(q.y - (0.45 + (fascia - 1.35) * 0.80)))), 0.0, 1.0); vec3 frame = vec3(0.09, 0.09, 0.095);
			float lit = max(late, 0.0); vec3 lampc = mix(vec3(1.0, 0.93, 0.80), vec3(0.86, 0.94, 1.0), step(0.6, h1(shop + 2.0))); vec3 inside;
			if (far_lod || px > 0.05) inside = vec3(0.55, 0.53, 0.48); else inside = room(q, vec3(bay, fascia - 0.4, 6.0), rd, 8.0 + mod(shop, 8.0), clamp(log2(px / bay * 256.0 * 2.0), 0.0, 5.0));
			float roll = fract(ly / 0.085); vec3 shutter = vec3(0.26, 0.26, 0.255) * (0.45 + 0.75 * sin(roll * 3.1416)) * (0.7 + 0.5 * nz.g); vec3 g = mix(vec3(0.02), frame, mull); g = mix(vec3(0.16) * nz.r, g, in_);
			c = mix(c, mix(g, shutter, step(0.5, shut)), open); float gl = open * in_ * (1.0 - mull) * (1.0 - step(0.5, shut)); glass = gl; rough = mix(rough, 0.6, open); nn *= 1.0 - open; if (shut > 0.5) nn.y += open * cos(roll * 3.1416) * 0.7 * fine;
			em += gl * inside * lampc * mix(0.10, mix(0.03, 1.5, lit), night) * mix(1.0, 0.55, step(lit, 0.5));
			// fascia sign with an emissive map, on a box that casts a soft contact shadow
			vec2 su = vec2((lx - 0.35) / (bay - 0.7), 1.0 - (ly - fascia + 0.80) / 0.72); ao *= 1.0 - 0.45 * boxm(lp, vec2(bay * 0.5, fascia - 0.56), vec2(bay * 0.5 - 0.30, 0.45), vec2(0.10)) * (1.0 - open);
			if (su.x > 0.0 && su.x < 1.0 && su.y > 0.0 && su.y < 1.0 && !far_lod) {
				float asp = (bay - 0.7) / 0.72 / 4.0; vec2 sq = vec2(clamp((su.x - 0.5) * max(1.0, asp) + 0.5, 0.004, 0.996), su.y); vec3 st = textureGrad(sign_tex, (vec2(mod(shop, 4.0), floor(shop / 4.0)) + sq) / vec2(4.0, 16.0), dFdx(UV) * vec2(0.25 / bay, 0.085), dFdy(UV) * vec2(0.25 / bay, 0.085)).rgb;
				float tube = 0.80 + 0.20 * sin(su.x * 3.1416 * max(3.0, floor(bay))); float rim = step(0.5, max(abs(su.x - 0.5), abs(su.y - 0.5)) * 2.0 - 0.45); c = mix(st * 0.8, vec3(0.08), step(0.965, max(abs(su.x - 0.5), abs(su.y - 0.5)) * 2.0)); rough = 0.35; nn = vec2(0.0); ao = 1.0;
				em += st * tube * mix(0.0, late > 0.5 ? 1.9 : 0.10, night);
			}
		} else {
			float pitch = style == 9 ? 1.6 : style == 6 ? 7.0 : house ? 2.7 : 2.5; float cols = max(1.0, floor((L - 0.7) / pitch)); float cw = (L - 0.5) / cols; float ci = floor((p.x - 0.25) / cw); float lx = p.x - 0.25 - ci * cw;
			vec2 hs = style == 9 ? vec2(cw * 0.47, fh * 0.34) : style == 5 ? vec2(0.95, 0.95) : style == 6 ? vec2(1.1, 0.4) : house ? vec2(0.46, 0.70) : vec2(0.52, 0.78); hs.x = min(hs.x, cw * 0.42); hs.y = min(hs.y, fh * 0.36);
			float r = h2(vec2(ci + seed * 200.0, fl * 7.0 + L)); bool has = L > 1.7 && !(style == 6 && fl < floors - 1.0) && (!house || r > 0.13); bool door = wall == 3 && fl < 0.5 && ci == floor(cols * 0.5); vec2 ctr = vec2(cw * 0.5, fh * 0.56); vec2 q = vec2(lx, ly);
			if (door) {
				vec2 dc = vec2(cw * 0.5, 1.10); float o = boxm(q, vec2(cw * 0.5, 1.18), vec2(0.62, 1.18), w); vec2 qi = q + rd.xy / rd.z * 0.07; float d = boxm(q, dc, vec2(0.48, 1.10), w); vec3 col = 0.45 * house_tint(h1(seed * 77.0)) + (h1(seed * 9.0) > 0.6 ? vec3(0.14, 0.0, 0.0) : vec3(0.0));
				vec2 pn = (qi - dc + vec2(0.48, 1.10)) / vec2(0.48, 0.73); vec2 e = abs(fract(pn) - 0.5); float press = smoothstep(0.38, 0.33, max(e.x, e.y * 0.9)); float side = 1.0 - boxm(qi, dc, vec2(0.48, 1.10), w); float light = boxm(qi, vec2(cw * 0.5, 1.88), vec2(0.30, 0.17), w);
				c = mix(c, vec3(0.64, 0.63, 0.60), o); c = mix(c, mix(col * (0.75 + 0.35 * press), vec3(0.30), side), d); c = mix(c, vec3(0.02), d * light); nn *= 1.0 - o; rough = mix(rough, 0.45, o); glass = d * light; ao *= mix(1.0, 0.6, d * side);
				float knob = boxm(q, vec2(cw * 0.5 + 0.38, 1.02), vec2(0.025), w); c = mix(c, vec3(0.6, 0.48, 0.25), knob); em += d * light * vec3(1.0, 0.75, 0.45) * 0.8 * night;
				vec2 lq = q - vec2(cw * 0.5 + 0.85, 1.95); float on = step(0.35, h1(seed * 41.0)); float lamp = boxm(lq, vec2(0.0), vec2(0.055, 0.10), w); c = mix(c, vec3(0.03), boxm(lq, vec2(0.0, 0.03), vec2(0.075, 0.16), w)); em += on * night * vec3(1.0, 0.72, 0.42) * (lamp * 9.0 + 0.10 / (1.0 + dot(lq, lq) * 14.0) * (1.0 - d)) * (lamp > 0.0 ? 1.0 : c.r * 2.0); // porch light and its glow on the wall
			} else if (has) {
				float o = boxm(q, ctr, hs + vec2(0.095), w); float sill = boxm(q, ctr - vec2(0.0, hs.y + 0.105), vec2(hs.x + 0.14, 0.035), w); float open = boxm(q, ctr, hs, w); vec3 trim = masonry ? vec3(0.46, 0.44, 0.40) : style == 9 ? vec3(0.11) : vec3(0.72, 0.71, 0.68);
				ao *= 1.0 - 0.5 * boxm(q, ctr - vec2(0.0, hs.y + 0.24), vec2(hs.x + 0.12, 0.10), vec2(0.08)) * (1.0 - o); c *= 1.0 - 0.22 * run * boxm(q, ctr - vec2(0.0, hs.y + 0.7), vec2(hs.x, 0.6), vec2(0.2)); // shadow and run-off below the sill
				if (house && !masonry && h1(seed * 19.0) > 0.55) { float sx = abs(q.x - ctr.x) - hs.x - 0.30; float m = smoothstep(0.17 + w.x, 0.17, abs(sx)) * smoothstep(hs.y + 0.06 + w.y, hs.y + 0.06, abs(q.y - ctr.y)); float sl = fract(q.y / 0.055); c = mix(c, 0.33 * house_tint(h1(seed * 53.0)) * (0.45 + 0.55 * sl), m); nn = mix(nn, vec2(0.0, -0.4 * fine), m); } // louvred shutters
				c = mix(c, trim * (0.92 + 0.16 * nz.g), max(o, sill)); nn *= 1.0 - max(o, sill); rough = mix(rough, 0.5, max(o, sill)); nn.y += sill * 0.5;
				vec2 g = q + rd.xy / rd.z * (masonry ? 0.13 : 0.07); float in_ = boxm(g, ctr, hs, w); vec2 e = g - ctr; float bar = max(smoothstep(0.024 + w.y, 0.024, abs(e.y)), smoothstep(0.035 + w.x, 0.035, hs.x - abs(e.x))); bar = max(bar, smoothstep(0.035 + w.y, 0.035, hs.y - abs(e.y)));
				if (style == 5 || style == 6 || (house && h1(seed * 7.0) > 0.6)) bar = max(bar, smoothstep(0.012 + w.x, 0.012, abs(e.x))); bar = clamp(bar, 0.0, 1.0);
				float bl = step(0.40, h1(r * 31.0)); float drop = ctr.y + hs.y - 2.0 * hs.y * h1(r * 57.0); float blind = bl * step(drop, g.y); float slat = 0.65 + 0.35 * smoothstep(0.1, 0.5, fract(g.y / 0.05)); float cur = (1.0 - bl) * step(0.35, h1(r * 23.0)) * smoothstep(hs.x * 0.42, hs.x * 0.52, abs(e.x) + 0.02 * sin(g.x * 70.0)); vec3 cloth = mix(vec3(0.55, 0.52, 0.46), house_tint(h1(r * 11.0)) * 0.8, 0.5) * (0.75 + 0.25 * sin(g.x * 70.0));
				float gl = open * in_ * (1.0 - bar); vec3 behind = mix(vec3(0.008), vec3(0.46, 0.44, 0.39) * slat, blind); behind = mix(behind, cloth * 0.6, cur); vec3 inner = mix(trim * 0.85, behind, 1.0 - bar); c = mix(c, mix(trim * 0.42, inner, in_), open); ao = mix(ao, 1.0, open); glass = gl; rough = mix(rough, 0.45, open * bar);
				float lit = step(r, mix(0.10, style == 9 ? 0.16 : style == 5 || style == 6 ? 0.05 : 0.24, 1.0)); float tv = step(0.86, h1(r * 91.0)); vec3 lc = mix(mix(vec3(1.0, 0.72, 0.42), vec3(1.0, 0.88, 0.70), h1(r * 17.0)), vec3(0.45, 0.62, 1.0) * (0.75 + 0.25 * sin(clock_s * 7.0 + r * 60.0)), tv);
				vec3 inside; float rw = min(cw, 4.2); if (far_lod || px > 0.05) inside = vec3(0.36, 0.32, 0.26); else inside = room(vec2(g.x - ctr.x + rw * 0.5, g.y - 0.05), vec3(rw, fh - 0.2, 3.6), rd, floor(h1(r * 43.0) * 8.0), clamp(log2(px / rw * 256.0 * 2.0), 0.0, 5.0));
				vec3 glow = mix(inside * 2.1, vec3(0.42, 0.38, 0.30) * slat, blind * 0.85); glow = mix(glow, cloth * 0.9, cur * 0.8); em += gl * glow * lc * mix(0.035, lit * 1.25, night);
				if (style == 8 || style == 3) { float ac = boxm(q, ctr - vec2(0.0, hs.y - 0.17), vec2(0.30, 0.19), w) * step(0.72, h1(r * 71.0)); float fin = step(0.4, fract(q.y / 0.045)); c = mix(c, vec3(0.45, 0.44, 0.42) * (0.45 + 0.55 * fin), ac); em *= 1.0 - ac; rough = mix(rough, 0.6, ac); glass *= 1.0 - ac; }
			}
		}
	}
	if (!house && style != 7) { float cap = smoothstep(H - 0.02 - w.y, H - 0.02, p.y); c = mix(c, vec3(0.38, 0.37, 0.35) * (0.8 + 0.4 * nz.r), cap * 0.85); nn *= 1.0 - cap; if (!far_lod) { float band = smoothstep(0.02 + w.y, 0.02, abs(p.y - H + 0.30) - 0.06); c = mix(c, c * 0.72 + 0.06, band); ao *= 1.0 - 0.45 * smoothstep(0.30, 0.0, H - 0.36 - p.y) * step(p.y, H - 0.36); } }
	c *= 1.0 - 0.28 * wetness * (1.0 - glass); rough = mix(rough, rough * 0.68, wetness * (0.6 + 0.4 * run));
	if (glass < 0.5) NORMAL = normalize(N + tx * nn.x + up * nn.y); else NORMAL = normalize(N + (tx * (nz.g - 0.5) + up * (nz.r - 0.5)) * 0.022); // panes are never quite flat
	ALBEDO = c; ROUGHNESS = mix(rough, 0.035, glass); METALLIC = metal * (1.0 - glass); SPECULAR = mix(0.4, 0.75, glass); EMISSION = em; AO = ao; AO_LIGHT_AFFECT = 0.45;
}
