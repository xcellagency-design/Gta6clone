class_name Materials
extends RefCounted
## One shared material per surface type, so thousands of meshes need only a few pipelines.

const TEX := "res://assets/textures/"
const LAYERS := ["asphalt", "concrete", "grass", "brick", "siding", "stucco", "shingle", "metal", "bark", "wood", "litter", "membrane"]
static var _cache := {}
static var _tex := {}

static func tex(n: String) -> Texture2D:
	if not _tex.has(n): _tex[n] = load(TEX + n + ".png")
	return _tex[n]

static func _shader(file: String, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load("res://game/shaders/%s.gdshader" % file)
	for k in params: m.set_shader_parameter(k, params[k])
	return m

## Shader material that samples the PBR texture arrays.
static var _means := PackedVector3Array()
static var _scales := PackedVector2Array()
static func pbr(file: String, params := {}) -> ShaderMaterial:
	if _means.is_empty():
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEX + "pbr/layers.json"))
		for n in LAYERS: var m: Array = d[n].mean; _means.append(Vector3(m[0], m[1], m[2])); _scales.append(Vector2(d[n].scale[0], d[n].scale[1]))
	var p := {"pbr_albedo": load(TEX + "pbr/albedo.jpg"), "pbr_normal": load(TEX + "pbr/normal.jpg"), "pbr_orh": load(TEX + "pbr/orh.jpg"), "pbr_mean": _means, "pbr_scale": _scales, "noise_tex": tex("noise")}
	p.merge(params); return _shader(file, p)

## `tint` is a linear colour. It goes in as a Vector3: the engine converts a Color from sRGB.
static func surface(layer: String, tint: Color, scale := 1.0, extra := {}) -> ShaderMaterial:
	var p := {"layer": LAYERS.find(layer), "tint": Vector3(tint.r, tint.g, tint.b), "tile": scale}; p.merge(extra); return pbr("surface", p)

static func _std(c: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = rough; m.metallic = metal; return m

static func _ground(kind: int, extra := {}) -> ShaderMaterial:
	var p := {"kind": kind}; p.merge(extra); return pbr("marking" if kind == 6 else "ground", p)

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
		"walls": return pbr("facade", {"sign_tex": tex("signs"), "room_tex": tex("pbr/rooms"), "far_lod": far})
		"roofs": return pbr("roof")
		"deck": return _shader("deck", {"noise_tex": tex("noise")})
		"wires": return _std(Color(0.015, 0.015, 0.017), 0.8)
		"lamp": return _shader("lamp")
		"leaf": return _shader("leaf", {"leaf_tex": tex("leaves")})
		"red_l": return _shader("signal", {"lamp": 0, "color": Color(1.0, 0.09, 0.05)})
		"amber_l": return _shader("signal", {"lamp": 1, "color": Color(1.0, 0.55, 0.05)})
		"green_l": return _shader("signal", {"lamp": 2, "color": Color(0.05, 1.0, 0.55)})
		"galv": return surface("concrete", Color(0.27, 0.28, 0.29), 0.9, {"metallic": 0.6, "relief": 0.0, "contrast": 0.35, "roughness": 0.48})
		"wood": return surface("wood", Color(0.135, 0.105, 0.08), 0.5, {"relief": 1.0})
		"black": return _std(Color(0.022, 0.022, 0.024), 0.85)
		"yellow": return _std(Color(0.55, 0.38, 0.04), 0.5)
		"sign_red": return _std(Color(0.45, 0.02, 0.02), 0.4)
		"white": return _std(Color(0.8, 0.8, 0.78), 0.45)
		"hydrant": return _std(Color(0.42, 0.03, 0.02), 0.45)
		"mail": return _std(Color(0.02, 0.06, 0.22), 0.4)
		"bark": return surface("bark", Color(0.105, 0.085, 0.066), 0.75, {"relief": 1.6})
		"bench": return surface("wood", Color(0.17, 0.11, 0.065), 0.6)
		"concrete": return surface("concrete", Color(0.30, 0.29, 0.27), 1.5)
		"brick": return surface("brick", Color(0.17, 0.085, 0.06), 0.96)
		"awning": return world("cloth", far)
		"painted": return surface("wood", Color(0.50, 0.49, 0.46), 1.0, {"relief": 0.5, "contrast": 0.35, "roughness": 0.6})
		"iron": return surface("concrete", Color(0.055, 0.050, 0.046), 0.7, {"metallic": 0.6, "relief": 0.0, "contrast": 0.5, "roughness": 0.55})
		"unit": return surface("stucco", Color(0.42, 0.42, 0.40), 1.2, {"relief": 0.0, "contrast": 0.5, "roughness": 0.5})
		"gutter": return _std(Color(0.60, 0.60, 0.58), 0.5)
		"clay": return surface("concrete", Color(0.30, 0.12, 0.065), 0.6)
		"roof_shingle": return surface("shingle", Color(0.085, 0.082, 0.080), 1.0)
		"cloth": return _shader("cloth", {"noise_tex": tex("noise")})
		"plastic": var m := _std(Color.WHITE, 0.45); m.vertex_color_use_as_albedo = true; return m
		"paint":  # parked and traffic cars: colour comes from the instance
			var m := _std(Color.WHITE, 0.32, 0.25); m.vertex_color_use_as_albedo = true; m.clearcoat_enabled = true; m.clearcoat = 0.8; m.clearcoat_roughness = 0.08; return m
		"glass":
			var m := _std(Color(0.012, 0.014, 0.017), 0.05); m.metallic_specular = 0.8; return m
		"rim": return _std(Color(0.42, 0.43, 0.45), 0.32, 0.9)
		"chrome": return _std(Color(0.7, 0.71, 0.73), 0.14, 1.0)
		"under", "trim": return _std(Color(0.018, 0.018, 0.02), 0.75)
		"headlight": return _shader("lens", {"unit": 2, "color": Color.WHITE, "plastic": Color(0.55, 0.57, 0.60)})
		"taillight": return _shader("lens", {"unit": 2, "plastic": Color(0.26, 0.010, 0.010)})
		"car_trim": return _std(Color(0.016, 0.016, 0.018), 0.55)
		"car_under": return _std(Color(0.010, 0.010, 0.011), 0.95)
		"car_chrome": return _std(Color(0.78, 0.79, 0.81), 0.07, 1.0)
		"car_rim": return _std(Color(0.42, 0.43, 0.45), 0.3, 0.9)
		"car_caliper": var m := _std(Color(0.42, 0.02, 0.015), 0.35); m.clearcoat_enabled = true; return m
		"car_bucket": return _std(Color(0.022, 0.022, 0.024), 0.30, 0.4)
		"car_grille", "grille": return _shader("grille")
		"car_tire", "tire": return _shader("tire", {"noise_tex": tex("noise")})
		"car_screen": return _shader("gauge", {"map": tex("pbr/screen"), "needles": 0.0, "power": 0.55})
		"car_interior": return surface("stucco", Color(0.016, 0.0155, 0.017), 0.22, {"relief": 0.5, "contrast": 0.5, "roughness": 0.72})
		"car_headliner": var m := surface("stucco", Color(0.11, 0.105, 0.098), 0.10, {"relief": 0.35, "contrast": 0.6}); return m
		"car_plate", "plate": var m := _std(Color(0.9, 0.9, 0.88), 0.4); m.albedo_texture = tex("pbr/plate") if n == "car_plate" else null; m.uv1_triplanar = n == "car_plate"; m.uv1_scale = Vector3(-1.0 / 0.31, 1.0 / 0.155, 1.0); m.uv1_offset = Vector3(0.5, 0.5 - 0.56 / 0.155, 0); return m
		"car_lens_clear": var m := _std(Color(0.30, 0.33, 0.36, 0.06), 0.02); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.metallic_specular = 0.6; return m
	push_warning("no material for '%s'" % n)
	return _std(Color(0.5, 0.5, 0.5))

static func setup_shared() -> void:
	# touch the common ones so their pipelines compile on the loading screen, not mid-drive
	for n in ["g_road", "g_park", "g_curb", "g_walk", "g_curbface", "g_grass", "g_drive", "g_white", "g_yellow", "walls", "roofs"]: world(n)
