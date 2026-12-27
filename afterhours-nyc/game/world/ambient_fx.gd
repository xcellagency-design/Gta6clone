class_name AmbientFx
extends Node3D
## Weather and street effects around the camera: rain splashes, steam from manholes on cold nights,
## leaves drifting down from the trees. Also publishes the player's wake to the cover shaders.

const STEAMERS := 4
var streamer: WorldStreamer
var _steam: Array[GPUParticles3D] = []
var _splash: GPUParticles3D
var _fall: GPUParticles3D
var _vents := {}   # cell key -> positions of steaming covers
var _timer := 0.0

func setup(s: WorldStreamer) -> void:
	streamer = s; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; s.cell_ready.connect(_on_cell); s.cell_unloaded.connect(func(k: Vector2i) -> void: _vents.erase(k))
	for i in STEAMERS: var g := FxKit.puff(34, 4.2, Color(0.70, 0.72, 0.76, 0.17), Vector2(0.45, 3.0), Vector2(0.5, 1.2), 0.32, 12.0, 0.5); g.amount_ratio = 1.0; g.preprocess = 3.0; add_child(g); _steam.append(g)
	var p := ParticleProcessMaterial.new(); p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX; p.emission_box_extents = Vector3(13, 0, 13); p.gravity = Vector3.ZERO; p.initial_velocity_min = 0.0; p.initial_velocity_max = 0.0; p.scale_min = 0.6; p.scale_max = 1.3; p.anim_speed_min = 1.0; p.anim_speed_max = 1.0
	var q := QuadMesh.new(); q.size = Vector2(0.10, 0.075); q.center_offset = Vector3(0, 0.037, 0); q.material = Materials._shader("splash"); _splash = FxKit.system(900, 0.20, q, p, 18.0); add_child(_splash)
	var f := ParticleProcessMaterial.new(); f.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX; f.emission_box_extents = Vector3(22, 2, 22); f.direction = Vector3(0.3, -1, 0.1); f.spread = 30.0; f.initial_velocity_min = 0.3; f.initial_velocity_max = 0.8; f.gravity = Vector3(0.12, -0.55, 0.05); f.damping_min = 0.1; f.damping_max = 0.3; f.turbulence_enabled = true; f.turbulence_noise_strength = 1.4; f.turbulence_influence_min = 0.05; f.turbulence_influence_max = 0.2; f.angular_velocity_min = -160.0; f.angular_velocity_max = 160.0; f.particle_flag_rotate_y = true
	var m := GroundCover._scatter(1, 0.0); m.surface_set_material(0, Materials._shader("litter", {"leaf_tex": Materials.tex("leaves")})); _fall = FxKit.system(36, 6.0, m, f, 30.0); _fall.preprocess = 5.0; add_child(_fall)

func _on_cell(k: Vector2i) -> void:
	var rows: PackedFloat32Array = streamer.cells[k].data.props.get("manhole", PackedFloat32Array()); var out := PackedVector3Array()
	for i in range(0, rows.size(), 6):
		var p := Vector3(k.x * streamer.cell_size + rows[i], rows[i + 1], k.y * streamer.cell_size + rows[i + 2])
		if absi(hash(Vector2i(roundi(p.x * 10), roundi(p.z * 10)))) % 7 == 0: out.append(p)
	_vents[k] = out

func update(cam: Vector3, car: VehicleController, sky: Atmosphere, dt: float) -> void:
	var c := car.global_position; RenderingServer.global_shader_parameter_set("wake", Vector4(c.x, c.y, c.z, absf(car.speed)))
	for f in get_tree().get_nodes_in_group(&"vehicle_fx"): f.night = sky.night
	var fwd := car.linear_velocity * 0.18; _splash.emitting = sky.rain > 0.0; _splash.visible = _splash.emitting; _splash.global_position = Vector3(c.x + fwd.x, streamer.ground_height(c.x, c.z) + 0.01, c.z + fwd.z)
	_fall.emitting = sky.rain <= 0.0; _fall.global_position = cam + Vector3(0, 6, 0) + car.linear_velocity * 1.2
	_timer -= dt
	if _timer > 0.0: return
	_timer = 0.5; var near := []
	if sky.night > 0.4:
		for k in _vents:
			for p in _vents[k]: var d := cam.distance_to(p); if d < 110.0: near.append([d, p])
		near.sort_custom(func(a, b): return a[0] < b[0])
	for i in STEAMERS:
		var on := i < near.size(); _steam[i].emitting = on
		if on and _steam[i].global_position.distance_to(near[i][1]) > 0.5 and not near.slice(0, STEAMERS).any(func(n): return _steam[i].global_position.distance_to(n[1]) < 0.5): _steam[i].global_position = near[i][1]; _steam[i].restart()
