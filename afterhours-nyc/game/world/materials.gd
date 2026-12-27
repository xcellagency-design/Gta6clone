class_name Materials
extends RefCounted
## One shared material per surface type, so thousands of meshes need only a few pipelines.

const TEX := "res://assets/textures/"
static var _cache := {}
static var _tex := {}

static func tex(n: String) -> Texture2D:
	if not _tex.has(n): _tex[n] = load(TEX + n + ".png")
	return _tex[n]

static func _shader(file: String, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load("res://game/shaders/%s.gdshader" % file)
	for k in params: m.set_shader_parameter(k, params[k])
	return m

static func _std(c: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = rough; m.metallic = metal; return m

static func _ground(kind: int, extra := {}) -> ShaderMaterial:
	var p := {"kind": kind, "noise_tex": tex("noise"), "asphalt_tex": tex("asphalt")}; p.merge(extra); return _shader("marking" if kind == 6 else "ground", p)

static func world(n: String, far := false) -> Material:
	var key := n + ("_far" if far else "")
	if not _cache.has(key): _cache[key] = _make(n, far)
	return _cache[key]

static func _make(n: String, far: bool) -> Material:
	match n:
		"g_road": return _ground(0)
		"g_park": return _ground(1)
		"g_walk", "g_curb": return _ground(2)
		"g_curbface": return _ground(3)
		"g_grass": return _ground(4)
		"g_drive": return _ground(5)
		"g_white":
			var m := _ground(6); m.render_priority = 1; return m
		"g_yellow":
			var m := _ground(6, {"mark_color": Color(0.66, 0.46, 0.10)}); m.render_priority = 1; return m
		"g_water": return _ground(7)
		"walls": return _shader("facade", {"noise_tex": tex("noise"), "brick_tex": tex("brick"), "sign_tex": tex("signs"), "far_lod": far})
		"roofs": return _shader("roof", {"noise_tex": tex("noise"), "shingle_tex": tex("shingle")})
		"deck": return _shader("deck", {"noise_tex": tex("noise")})
		"wires": return _std(Color(0.015, 0.015, 0.017), 0.8)
		"lamp": return _shader("lamp")
		"leaf": return _shader("leaf", {"leaf_tex": tex("leaves")})
		"red_l": return _shader("signal", {"lamp": 0, "color": Color(1.0, 0.09, 0.05)})
		"amber_l": return _shader("signal", {"lamp": 1, "color": Color(1.0, 0.55, 0.05)})
		"green_l": return _shader("signal", {"lamp": 2, "color": Color(0.05, 1.0, 0.55)})
		"galv": return _std(Color(0.36, 0.37, 0.38), 0.5, 0.7)
		"wood": return _std(Color(0.13, 0.10, 0.075), 0.95)
		"black", "tire": return _std(Color(0.022, 0.022, 0.024), 0.85)
		"yellow": return _std(Color(0.55, 0.38, 0.04), 0.5)
		"sign_red": return _std(Color(0.45, 0.02, 0.02), 0.4)
		"white": return _std(Color(0.8, 0.8, 0.78), 0.45)
		"hydrant": return _std(Color(0.42, 0.03, 0.02), 0.45)
		"mail": return _std(Color(0.02, 0.06, 0.22), 0.4)
		"bark": return _std(Color(0.10, 0.075, 0.055), 0.95)
		"bench": return _std(Color(0.16, 0.11, 0.07), 0.8)
		"paint":  # parked and traffic cars: colour comes from the instance
			var m := _std(Color.WHITE, 0.32, 0.25); m.vertex_color_use_as_albedo = true; m.clearcoat_enabled = true; m.clearcoat = 0.8; m.clearcoat_roughness = 0.08; return m
		"glass":
			var m := _std(Color(0.012, 0.014, 0.017), 0.05); m.metallic_specular = 0.8; return m
		"rim": return _std(Color(0.42, 0.43, 0.45), 0.32, 0.9)
		"chrome": return _std(Color(0.7, 0.71, 0.73), 0.14, 1.0)
		"under", "trim": return _std(Color(0.018, 0.018, 0.02), 0.75)
		"headlight": return _std(Color(0.62, 0.64, 0.66), 0.12, 0.4)
		"taillight": return _std(Color(0.22, 0.008, 0.008), 0.15)
	push_warning("no material for '%s'" % n)
	return _std(Color(0.5, 0.5, 0.5))

static func setup_shared() -> void:
	# touch the common ones so their pipelines compile on the loading screen, not mid-drive
	for n in ["g_road", "g_park", "g_curb", "g_walk", "g_curbface", "g_grass", "g_drive", "g_white", "g_yellow", "walls", "roofs"]: world(n)
