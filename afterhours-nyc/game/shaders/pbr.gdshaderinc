// PBR surface library. Layer ids match LAYERS in tools/make_pbr.py: change both together.
#define ASPHALT 0
#define CONCRETE 1
#define GRASS 2
#define BRICK 3
#define SIDING 4
#define STUCCO 5
#define SHINGLE 6
#define METAL 7
#define BARK 8
#define WOOD 9
#define LITTER 10
#define MEMBRANE 11
uniform sampler2DArray pbr_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray pbr_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray pbr_orh : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 pbr_scale[12];          // repeats per unit of uv, so a photo scan keeps its true size
uniform vec3 pbr_mean[12];           // average albedo of each layer, so a surface can be re-tinted
global uniform float detail;         // 0 low, 1 medium, 2 high

struct Surf { vec3 albedo; vec3 normal; float ao; float rough; float height; };

Surf pbr(int layer, vec2 uv) {
	vec3 p = vec3(uv * pbr_scale[layer], float(layer)); vec3 o = texture(pbr_orh, p).rgb;
	return Surf(texture(pbr_albedo, p).rgb, texture(pbr_normal, p).xyz * 2.0 - 1.0, o.r, o.g, o.b);
}
Surf surf_mix(Surf a, Surf b, float t) {
	return Surf(mix(a.albedo, b.albedo, t), mix(a.normal, b.normal, t), mix(a.ao, b.ao, t), mix(a.rough, b.rough, t), mix(a.height, b.height, t));
}
// Same surface without visible tiling: two shifted copies, chosen by a slow random field `k` (0-1)
// and blended over a narrow, height-dependent edge.
Surf pbr_untiled(int layer, vec2 uv, float k) {
	uv *= pbr_scale[layer]; float l = k * 8.0; float i = floor(l); float f = fract(l); vec2 a = sin(vec2(3.0, 7.0) * i); vec2 b = sin(vec2(3.0, 7.0) * (i + 1.0));
	vec2 dx = dFdx(uv); vec2 dy = dFdy(uv); vec3 pa = vec3(uv + a, float(layer)); vec3 pb = vec3(uv + b, float(layer));
	vec3 oa = textureGrad(pbr_orh, pa, dx, dy).rgb; vec3 ob = textureGrad(pbr_orh, pb, dx, dy).rgb; float t = smoothstep(0.25, 0.75, f + 0.35 * (ob.b - oa.b));
	return Surf(mix(textureGrad(pbr_albedo, pa, dx, dy).rgb, textureGrad(pbr_albedo, pb, dx, dy).rgb, t), mix(textureGrad(pbr_normal, pa, dx, dy).xyz, textureGrad(pbr_normal, pb, dx, dy).xyz, t) * 2.0 - 1.0, mix(oa.r, ob.r, t), mix(oa.g, ob.g, t), mix(oa.b, ob.b, t));
}
// Steep parallax. `rd` = view ray in surface space (x, y along the texture in tiles, z into the surface).
vec2 parallax(int layer, vec2 uv, vec3 rd, float depth, int steps) {
	vec2 sc = pbr_scale[layer]; vec2 dx = dFdx(uv) * sc; vec2 dy = dFdy(uv) * sc; vec2 dir = rd.xy / max(rd.z, 0.18) * depth; float s = 1.0 / float(steps); float d = 0.0; float prev = 0.0; float h = 0.0;
	for (int i = 0; i <= steps; i++) {
		h = 1.0 - textureGrad(pbr_orh, vec3((uv + dir * d) * sc, float(layer)), dx, dy).b;
		if (d >= h) { float a = d - h; float b = max(prev, 1e-4); return uv + dir * (d - s * a / (a + b)); }
		prev = h - d; d += s;
	}
	return uv + dir;
}
