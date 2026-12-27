shader_type spatial;
render_mode cull_disabled;
// Pedestrians: one mesh per body type, drawn as instances. The vertex stage bends the legs, arms and
// head through a walk cycle, so no skeleton is needed. UV = (region, limb), see build_people.py.
// INSTANCE_CUSTOM: walk phase, stride (0 standing, 1 walking, 2 running), seed, pose. COLOR: jacket.
uniform float shoulder = 0.18;
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform float wetness; global uniform float clock_s;
varying vec3 lp; varying vec3 ln; varying flat int region; varying flat int limb; varying flat vec4 who; varying flat vec3 top;

const float HIP = 0.93; const float KNEE = 0.50; const float ANKLE = 0.09; const float SHOULDER = 1.42; const float ELBOW = 1.13;
void turn(inout vec3 v, inout vec3 n, float y, float z, float a) { // about the x axis; positive swings a hanging limb forward
	float s = sin(a); float c = cos(a); vec2 q = v.yz - vec2(y, z); v.yz = vec2(y + q.x * c + q.y * s, z - q.x * s + q.y * c); n.yz = vec2(n.y * c + n.z * s, -n.y * s + n.z * c);
}
void leg(inout vec3 v, inout vec3 n, float ph, float amp, float limp) {
	float y0 = v.y; float walk = min(amp, 1.0); float run = max(amp - 1.0, 0.0); float th = (0.44 * walk + 0.24 * run) * sin(ph) + 0.05 * walk + 0.16 * run + limp * 0.5;
	float k = 0.06 * walk + (0.92 * walk + 0.55 * run) * pow(max(0.0, cos(ph + 0.35)), 1.5) + limp * 0.9; float foot = clamp(-(th - k) * 0.75, -0.35, 0.60) + 0.35 * walk * max(0.0, -sin(ph)) * max(0.0, cos(ph + 0.9));
	turn(v, n, ANKLE, -0.01, -foot * smoothstep(ANKLE + 0.09, ANKLE + 0.01, y0) * 0.55); turn(v, n, KNEE, 0.0, -k * smoothstep(KNEE + 0.07, KNEE - 0.07, y0)); turn(v, n, HIP, 0.0, th * smoothstep(HIP + 0.02, HIP - 0.14, y0));
}
void arm(inout vec3 v, inout vec3 n, float ph, float amp, float pose, float s) {
	float y0 = v.y; float walk = min(amp, 1.0); float run = max(amp - 1.0, 0.0); float a = (0.40 * walk + 0.35 * run) * sin(ph) - 0.03; float e = 0.16 + 0.14 * walk + 0.18 * walk * sin(ph) + 1.0 * run;
	if (s < 0.0 && pose == 1.0) { a = 0.52 + 0.03 * sin(ph * 2.0) * walk; e = 1.62; } else if (s < 0.0 && pose == 2.0) { a = 0.42; e = 2.15; } else if (pose == 3.0) { a = 0.9 + 0.5 * s; e = 0.7; }
	turn(v, n, ELBOW, 0.0, e * smoothstep(ELBOW + 0.06, ELBOW - 0.06, y0)); turn(v, n, SHOULDER, 0.0, a * smoothstep(SHOULDER + 0.05, SHOULDER - 0.05, y0));
	if (pose == 3.0) { float o = s * 0.7; vec2 q = v.xy - vec2(s * shoulder, SHOULDER); v.xy = vec2(s * shoulder, SHOULDER) + vec2(q.x * cos(o) - q.y * sin(o), q.x * sin(o) + q.y * cos(o)); }
}
void vertex() {
	region = int(UV.x + 0.5); limb = int(UV.y + 0.5); lp = VERTEX; ln = NORMAL; who = INSTANCE_CUSTOM; top = COLOR.rgb; vec3 v = VERTEX; vec3 n = NORMAL; float ph = who.x; float amp = who.y; float pose = floor(who.w + 0.5); float limp = pose == 3.0 ? 0.6 : 0.0;
	float walk = min(amp, 1.0); float swing = 0.44 * walk + 0.24 * max(amp - 1.0, 0.0);
	if (limb == 1) leg(v, n, ph, amp, limp); else if (limb == 2) leg(v, n, ph + PI, amp, limp * 0.4);
	else if (limb == 3) arm(v, n, ph + PI, amp, pose, 1.0); else if (limb == 4) arm(v, n, ph, amp, pose, -1.0);
	else if (limb == 5) { turn(v, n, 1.50, -0.01, pose == 1.0 ? -0.38 : -0.04 * walk); float a = pose == 1.0 ? 0.0 : 0.25 * sin(who.z * 40.0 + clock_s * 0.35) * smoothstep(1.48, 1.58, lp.y); v.xz = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * v.xz; }
	else if (limb == 6) { float side = smoothstep(-0.10, 0.10, v.x); float th = swing * sin(ph) * (side * 2.0 - 1.0); th = lp.z > 0.0 ? max(th, 0.0) : min(th, 0.0); th = mix(th, abs(swing * sin(ph)) * sign(lp.z) * 0.6, 0.35) * smoothstep(0.02, 0.10, abs(lp.z)); turn(v, n, HIP + 0.04, 0.0, (th + 0.03 * sin(ph * 2.0) * walk) * smoothstep(HIP + 0.04, HIP - 0.20, lp.y)); }
	else if (limb == 7) {
		vec3 hand = vec3(-(shoulder + 0.040), 0.765, 0.045); vec3 hn = vec3(0.0, 0.0, 1.0);
		if (region == 9 && pose == 1.0) arm(v, n, ph, amp, pose, -1.0);
		else { arm(hand, hn, ph, amp, pose, -1.0); if (region == 6 && pose == 2.0) { v = lp; float t = -0.16; v.yz = vec2(v.y * cos(t) - v.z * sin(t), v.y * sin(t) + v.z * cos(t)); v += hand; } else v = hand; }
	}
	float up = smoothstep(0.95, 1.40, lp.y); if (limb >= 1 && limb <= 2) up = 0.0; float tw = -0.10 * walk * sin(ph) * up; v.xz = mat2(vec2(cos(tw), -sin(tw)), vec2(sin(tw), cos(tw))) * v.xz; v.z += (0.030 * walk + 0.10 * max(amp - 1.0, 0.0)) * up;
	v.x += 0.016 * walk * cos(ph) * smoothstep(0.1, 0.9, lp.y); v.y -= 0.84 * (1.0 - cos(swing * sin(ph))) - 0.004 * up * sin(clock_s * 1.6 + who.z * 30.0) * (1.0 - walk);
	VERTEX = v; NORMAL = normalize(n);
}
float h1(float x) { return fract(sin(x * 91.7 + 3.1) * 43758.5); }
void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;
	const vec3 SKIN[6] = vec3[](vec3(0.56, 0.36, 0.27), vec3(0.47, 0.28, 0.19), vec3(0.36, 0.20, 0.125), vec3(0.24, 0.125, 0.075), vec3(0.135, 0.068, 0.042), vec3(0.60, 0.41, 0.32));
	const vec3 HAIR[6] = vec3[](vec3(0.010, 0.008, 0.007), vec3(0.022, 0.013, 0.008), vec3(0.055, 0.028, 0.014), vec3(0.15, 0.085, 0.035), vec3(0.20, 0.19, 0.18), vec3(0.012, 0.010, 0.010));
	const vec3 LEGS[7] = vec3[](vec3(0.022, 0.034, 0.066), vec3(0.045, 0.072, 0.125), vec3(0.012, 0.012, 0.014), vec3(0.18, 0.145, 0.095), vec3(0.055, 0.056, 0.060), vec3(0.030, 0.034, 0.028), vec3(0.075, 0.10, 0.145));
	const vec3 SHOE[5] = vec3[](vec3(0.55, 0.54, 0.52), vec3(0.014, 0.013, 0.013), vec3(0.085, 0.045, 0.022), vec3(0.10, 0.10, 0.11), vec3(0.34, 0.05, 0.04));
	float s = who.z; vec3 an = abs(ln); vec2 uv = an.x > an.z ? lp.zy : lp.xy; vec4 nz = texture(noise_tex, uv * 1.4 + s * 7.0); vec4 fine = texture(noise_tex, uv * 9.0); vec3 c = vec3(0.3); float rough = 0.85; float spec = 0.3; float cloth = 0.0;
	if (region == 0) {
		c = SKIN[int(h1(s) * 5.99)]; rough = 0.52; spec = 0.45;
		if (limb == 5 && lp.z > 0.03) {
			vec2 p = vec2(abs(lp.x), lp.y - 1.632); vec3 hair = HAIR[int(h1(s + 1.7) * 5.99)]; float eye = 1.0 - smoothstep(0.75, 1.0, length((p - vec2(0.030, 0.010)) / vec2(0.0135, 0.0058))); float iris = 1.0 - smoothstep(0.0042, 0.0052, length(p - vec2(0.030, 0.0105)));
			c *= 1.0 - 0.38 * exp(-dot((p - vec2(0.030, 0.012)) / vec2(0.019, 0.014), (p - vec2(0.030, 0.012)) / vec2(0.019, 0.014))); c = mix(c, vec3(0.50, 0.48, 0.45), eye * 0.85); c = mix(c, vec3(0.020, 0.012, 0.008), iris); rough = mix(rough, 0.08, eye);
			c = mix(c, hair + 0.01, (1.0 - smoothstep(0.55, 1.0, length((p - vec2(0.031, 0.032)) / vec2(0.019, 0.0050)))) * 0.85); float lip = 1.0 - smoothstep(0.6, 1.0, length((p - vec2(0.0, -0.057)) / vec2(0.024, 0.0095))); c = mix(c, c * vec3(1.0, 0.55, 0.52), lip * 0.75); c *= 1.0 - 0.55 * lip * (1.0 - smoothstep(0.0, 0.0022, abs(p.y + 0.0565)));
			c *= mix(vec3(1.0), vec3(1.12, 0.90, 0.86), exp(-dot((p - vec2(0.043, -0.022)) / 0.018, (p - vec2(0.043, -0.022)) / 0.018))); c *= 1.0 - 0.5 * exp(-dot((p - vec2(0.008, -0.034)) / vec2(0.005, 0.003), (p - vec2(0.008, -0.034)) / vec2(0.005, 0.003)));
		}
	} else if (region == 1) { c = HAIR[int(h1(s + 1.7) * 5.99)] * (0.7 + 0.8 * texture(noise_tex, vec2(atan(lp.x, lp.z) * 3.0, lp.y * 0.6)).r); rough = 0.50; spec = 0.45; }
	else if (region == 2) { c = top; cloth = 1.0; float zip = step(abs(lp.x), 0.0035) * step(0.05, lp.z) * step(0.0, 0.5 - h1(s + 4.0)); c = mix(c, vec3(0.30), zip * float(limb == 0)); rough = h1(s + 2.0) < 0.35 ? 0.55 : 0.88; if (limb == 3 || limb == 4) c *= 1.0 - 0.35 * smoothstep(0.885, 0.880, lp.y); }
	else if (region == 3) { c = LEGS[int(h1(s + 5.3) * 6.99)]; cloth = 1.0; rough = 0.92; c *= 1.0 + 0.45 * smoothstep(0.62, 0.40, abs(lp.y - 0.62) * 2.0) * step(0.02, lp.z); }
	else if (region == 4) { c = SHOE[int(h1(s + 6.1) * 4.99)]; rough = 0.6; }
	else if (region == 5) { c = mix(vec3(0.018, 0.018, 0.020), vec3(0.075, 0.045, 0.028), step(0.6, h1(s + 7.7))); rough = 0.6; cloth = 0.4; }
	else if (region == 6) { c = mix(vec3(0.012, 0.012, 0.014), top * 0.7 + 0.01, step(0.6, h1(s + 8.8))); rough = mix(0.7, 0.25, wetness); BACKLIGHT = c * 0.4; }
	else if (region == 7) { c = vec3(0.45, 0.45, 0.44); cloth = 1.0; }
	else if (region == 8) { c = h1(s + 6.1) * 4.99 < 1.0 ? vec3(0.55) : vec3(0.02); }
	else { c = vec3(0.01); rough = 0.12; spec = 0.6; if (lp.z < 0.071 || true) EMISSION = vec3(0.45, 0.60, 0.85) * step(0.5, -ln.z) * 1.1 * step(abs(lp.x + shoulder + 0.040), 0.032) * step(abs(lp.y - 0.742), 0.069); }
	c *= mix(1.0, (0.70 + 0.45 * nz.r) * (0.90 + 0.20 * fine.r), cloth); float wet = wetness * (region == 2 || region == 3 || region == 1 ? 0.35 : 0.1) * smoothstep(-0.2, 0.7, ln.y + 0.35);
	vec2 st = uv * vec2(1.6, 0.8) + s * 7.0; float f0 = texture(noise_tex, st).r; vec2 fold = vec2(texture(noise_tex, st + vec2(0.02, 0.0)).r, texture(noise_tex, st + vec2(0.0, 0.02)).r) - f0; NORMAL = normalize(NORMAL + vec3(fold, 0.0) * cloth * 1.3); ALBEDO = c * (1.0 - wet); ROUGHNESS = mix(rough, 0.5, wet); SPECULAR = spec; AO = mix(0.55, 1.0, smoothstep(0.0, 0.35, lp.y)); AO_LIGHT_AFFECT = 0.25;
	if (region != 6) { float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0); ALBEDO += c * rim * cloth * 0.6; }
}
