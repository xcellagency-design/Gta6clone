class_name Atmosphere
extends Node3D
## Sky, sun, fog, exposure and weather for the whole scene. `apply(preset)` sets everything;
## values can also be blended over time for changing weather.

const PRESETS := {
	"after_rain": {"name": "Night, after rain", "night": 1.0, "wet": 0.85, "rain": 0.0, "zenith": "#0c1018", "horizon": "#2a2a2e", "cloud_lit": "#3a3634", "cloud_dark": "#14161c", "glow": "#5a4232", "cover": 0.72, "stars": 0.1, "sky_e": 0.55, "amb": 0.72, "sun_e": 0.05, "sun_c": "#9fb4d8", "sun_deg": [-48, 35], "fog": 0.0024, "fog_c": "#1d1d22", "exp": 1.5},
	"clear_night": {"name": "Clear night", "night": 1.0, "wet": 0.0, "rain": 0.0, "zenith": "#070a12", "horizon": "#25262d", "cloud_lit": "#24242a", "cloud_dark": "#0c0e14", "glow": "#4c382c", "cover": 0.28, "stars": 1.0, "sky_e": 0.5, "amb": 0.62, "sun_e": 0.08, "sun_c": "#a9bde0", "sun_deg": [-42, 150], "fog": 0.0009, "fog_c": "#17181e", "exp": 1.5},
	"night_rain": {"name": "Night, raining", "night": 1.0, "wet": 1.0, "rain": 1.0, "zenith": "#11131a", "horizon": "#2c2b2e", "cloud_lit": "#38332f", "cloud_dark": "#181a20", "glow": "#5e4636", "cover": 0.95, "stars": 0.0, "sky_e": 0.55, "amb": 0.70, "sun_e": 0.0, "sun_c": "#9fb4d8", "sun_deg": [-48, 35], "fog": 0.0052, "fog_c": "#232327", "exp": 1.5},
	"dusk": {"name": "Dusk", "night": 0.75, "wet": 0.15, "rain": 0.0, "zenith": "#2a3a5c", "horizon": "#b07a5a", "cloud_lit": "#a87868", "cloud_dark": "#4a4c60", "glow": "#7a4a2c", "cover": 0.45, "stars": 0.05, "sky_e": 0.55, "amb": 0.5, "sun_e": 0.35, "sun_c": "#ff9a60", "sun_deg": [-4, 95], "fog": 0.0016, "fog_c": "#6b5a5c", "exp": 1.0},
	"overcast": {"name": "Overcast day", "night": 0.0, "wet": 0.25, "rain": 0.0, "zenith": "#8d99a6", "horizon": "#bfc4c8", "cloud_lit": "#c6cacd", "cloud_dark": "#8b929a", "glow": "#000000", "cover": 0.95, "stars": 0.0, "sky_e": 0.95, "amb": 1.0, "sun_e": 0.55, "sun_c": "#f2f0ea", "sun_deg": [-52, 40], "fog": 0.0014, "fog_c": "#a9aeb3", "exp": 0.8},
	"day": {"name": "Clear day", "night": 0.0, "wet": 0.0, "rain": 0.0, "zenith": "#3f6ea8", "horizon": "#b9cbd8", "cloud_lit": "#f0f0ee", "cloud_dark": "#a7b2be", "glow": "#000000", "cover": 0.38, "stars": 0.0, "sky_e": 0.95, "amb": 0.9, "sun_e": 2.2, "sun_c": "#fff1de", "sun_deg": [-38, 130], "fog": 0.0007, "fog_c": "#a9bccb", "exp": 0.72},
}
var env := Environment.new()
var blur: MotionBlur
var sun := DirectionalLight3D.new()
var night := 1.0
var wetness := 0.85
var rain := 0.0
var preset := ""
var _sky := ShaderMaterial.new()
var _rain_fx: GPUParticles3D
var _clock := 0.0

func _ready() -> void:
	_sky.shader = preload("res://game/shaders/sky.gdshader"); _sky.set_shader_parameter("noise_tex", Materials.tex("noise"))
	_sky.set_shader_parameter("cloud_vol", _volume())
	var s := Sky.new(); s.sky_material = _sky; s.radiance_size = Sky.RADIANCE_SIZE_256; s.process_mode = Sky.PROCESS_MODE_QUALITY
	env.background_mode = Environment.BG_SKY; env.sky = s; env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.adjustment_enabled = true; env.adjustment_saturation = 1.18; env.adjustment_contrast = 1.06
	env.glow_enabled = true; env.glow_intensity = 0.45; env.glow_bloom = 0.0; env.glow_hdr_threshold = 1.25; env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.fog_enabled = true; env.fog_sky_affect = 0.0; env.fog_aerial_perspective = 0.35
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	blur = MotionBlur.new(); var comp := Compositor.new(); comp.compositor_effects = [blur]; we.compositor = comp
	sun.shadow_enabled = true; sun.directional_shadow_max_distance = 220.0; sun.directional_shadow_blend_splits = true; sun.shadow_blur = 1.2; sun.light_angular_distance = 0.6; add_child(sun)
	apply_quality()

## The 64^3 cloud volume is stored as an 8x8 sheet of slices.
static var _vol: ImageTexture3D
static func _volume() -> ImageTexture3D:
	if _vol: return _vol
	var img: Image = Materials.tex("pbr/cloud_noise").get_image(); var out: Array[Image] = []
	if img.is_compressed(): img.decompress()
	img.clear_mipmaps()
	for i in 64: out.append(img.get_region(Rect2i((i % 8) * 64, (i / 8) * 64, 64, 64)))
	_vol = ImageTexture3D.new(); _vol.create(img.get_format(), 64, 64, 64, false, out); return _vol

func apply_quality() -> void:
	var q: int = Settings.get_value("quality")
	RenderingServer.global_shader_parameter_set("detail", float(q)); _sky.set_shader_parameter("cloud_steps", [0, 28, 56][q])
	blur.configure(Settings.get_value("motion_blur"), q)
	var vp := get_viewport()
	if vp: vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	env.ssil_enabled = q >= 2; env.ssil_radius = 4.0; env.ssil_intensity = 0.8
	env.ssao_enabled = q >= 1; env.ssao_radius = 1.6; env.ssao_intensity = 1.6
	env.ssr_enabled = q >= 1; env.ssr_max_steps = [16, 40, 72][q]; env.ssr_fade_in = 0.12; env.ssr_fade_out = 2.0; env.ssr_depth_tolerance = 0.5
	env.volumetric_fog_enabled = q >= 1; env.volumetric_fog_length = 90.0; env.volumetric_fog_detail_spread = 2.0; env.volumetric_fog_ambient_inject = 0.3; env.volumetric_fog_anisotropy = 0.55
	RenderingServer.environment_set_volumetric_fog_volume_size([48, 64, 112][q], [48, 64, 96][q]); RenderingServer.environment_set_volumetric_fog_filter_active(true)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if q >= 1 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS

func apply(id: String) -> void:
	if not PRESETS.has(id): id = "after_rain"
	preset = id; var p: Dictionary = PRESETS[id]
	night = p.night; wetness = p.wet; rain = p.rain
	for k in ["zenith", "horizon", "cloud_lit", "cloud_dark", "glow"]: _sky.set_shader_parameter(k, Color(p[k]))
	# light returned by the ground: about 0.13 albedo under the sun and sky, so shaded sides of cars and eaves are not black
	var bounce := Color(p.horizon).srgb_to_linear() * 0.12 + Color(p.sun_c).srgb_to_linear() * (float(p.sun_e) * 0.08 * (1.0 - night)); bounce.a = 1.0; _sky.set_shader_parameter("ground", bounce.linear_to_srgb())
	_sky.set_shader_parameter("cloud_cover", p.cover); _sky.set_shader_parameter("stars", p.stars); _sky.set_shader_parameter("energy", p.sky_e)
	env.ambient_light_energy = p.amb; env.ambient_light_color = Color("#6d7488"); env.ambient_light_sky_contribution = 1.0 - 0.75 * night;  # moonless night still needs readable shapes
	env.tonemap_exposure = p.exp
	sun.light_energy = p.sun_e; sun.light_color = Color(p.sun_c); sun.rotation_degrees = Vector3(p.sun_deg[0], p.sun_deg[1], 0); sun.visible = p.sun_e > 0.0; sun.shadow_enabled = p.sun_e > 0.2
	env.fog_density = p.fog; env.fog_light_color = Color(p.fog_c); env.fog_light_energy = 1.0
	env.volumetric_fog_density = p.fog * 2.2 if night > 0.5 else p.fog * 0.6; env.volumetric_fog_albedo = Color(0.82, 0.84, 0.88)
	RenderingServer.global_shader_parameter_set("night", night); RenderingServer.global_shader_parameter_set("wetness", wetness); RenderingServer.global_shader_parameter_set("rain", rain)
	Events.wetness_changed.emit(wetness)
	_set_rain(rain > 0.0)

func _set_rain(on: bool) -> void:
	if on and _rain_fx == null:
		var g := GPUParticles3D.new(); g.amount = 2600; g.lifetime = 0.75; g.local_coords = false; g.visibility_aabb = AABB(Vector3(-20, -16, -20), Vector3(40, 32, 40)); g.preprocess = 0.7
		var m := ParticleProcessMaterial.new(); m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX; m.emission_box_extents = Vector3(15, 1, 15); m.direction = Vector3(0.05, -1, 0); m.spread = 1.5; m.initial_velocity_min = 13.0; m.initial_velocity_max = 16.0; m.gravity = Vector3(0, -4, 0); g.process_material = m
		var q := QuadMesh.new(); q.size = Vector2(0.007, 0.42); var sm := StandardMaterial3D.new(); sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; sm.albedo_color = Color(0.72, 0.76, 0.82, 0.16); sm.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y; sm.cull_mode = BaseMaterial3D.CULL_DISABLED; sm.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA; sm.distance_fade_min_distance = 1.2; sm.distance_fade_max_distance = 5.0; q.material = sm; g.draw_pass_1 = q
		g.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(g); _rain_fx = g
	if _rain_fx: _rain_fx.emitting = on; _rain_fx.visible = on

func follow(cam: Vector3, vel: Vector3, dt: float) -> void:
	_clock = fmod(_clock + dt, 5600.0); RenderingServer.global_shader_parameter_set("clock_s", _clock)
	if _rain_fx: _rain_fx.global_position = cam + Vector3(0, 9, 0) + vel * 0.45

func clock() -> float: return _clock
