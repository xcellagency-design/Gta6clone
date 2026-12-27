class_name VehicleFx
extends Node3D
## Everything a car throws up or leaves behind: tyre marks, smoke, spray, sparks, exhaust, leaves
## in its wake, and the ribbons drawn by its tail lamps and wet tyres.

const MARKS := 900
var _lamp := Vector3.ZERO
var _pipe := Vector3.ZERO
var _tread := 0.21
var car: VehicleController
var night := 0.0
var _mm := MultiMesh.new()
var _next := 0
var _last: Array[Vector3] = [Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF]
var _smoke: Array[GPUParticles3D] = []
var _spray: Array[GPUParticles3D] = []
var _exhaust: Array[GPUParticles3D] = []
var _drops: GPUParticles3D
var _dust: GPUParticles3D
var _leaves: GPUParticles3D
var _burst: GPUParticles3D
var _scrape: GPUParticles3D
var _streaks: Array[Trail3D] = []
var _tracks: Array[Trail3D] = []
var _streak_mat := Materials._shader("ribbon", {"color": Color(1.0, 0.035, 0.015)})
var _track_mat := Materials._shader("ribbon", {"noise_tex": Materials.tex("noise")})

func setup(c: VehicleController, is_player := true) -> void:
	car = c; _lamp = VehicleSpec.point(c.spec, "tail_lamps"); _pipe = VehicleSpec.point(c.spec, "exhausts"); _tread = float(c.spec.wheels.get("width", 0.235)) * 0.9; add_to_group(&"vehicle_fx"); top_level = true; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var q := PlaneMesh.new(); q.size = Vector2(1, 1); q.material = Materials._shader("skid", {"noise_tex": Materials.tex("noise")}); q.material.render_priority = 2
	_mm.transform_format = MultiMesh.TRANSFORM_3D; _mm.use_colors = true; _mm.mesh = q; _mm.instance_count = MARKS
	for i in MARKS: _mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	var mi := MultiMeshInstance3D.new(); mi.multimesh = _mm; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.custom_aabb = AABB(Vector3(-4000, -200, -4000), Vector3(8000, 400, 8000)); add_child(mi)
	var full := is_player and int(Settings.get_value("quality")) > 0
	for i in 2:
		_smoke.append(FxKit.puff(110 if full else 40, 2.1, Color(0.80, 0.80, 0.82, 0.55), Vector2(0.6, 3.8), Vector2(0.5, 1.9), 0.45)); _spray.append(FxKit.puff(56 if full else 26, 0.75, Color(0.62, 0.66, 0.70, 0.20), Vector2(0.35, 2.3), Vector2(0.8, 2.6), 0.2, 34.0, 0.4))
		add_child(_smoke[i]); add_child(_spray[i])
		var r := FxKit.ribbon(1, _tread, 2.6, _track_mat, true); add_child(r); _tracks.append(r)
	if is_player:
		for i in 2:
			var s := FxKit.ribbon(0, 0.10, 0.11, _streak_mat, false); add_child(s); _streaks.append(s)
			var e := FxKit.puff(14, 1.3, Color(0.72, 0.74, 0.78, 0.13), Vector2(0.10, 0.85), Vector2(0.3, 0.8), 0.25, 14.0, 0.2); add_child(e); _exhaust.append(e)
		_dust = FxKit.puff(40, 1.5, Color(0.30, 0.25, 0.18, 0.30), Vector2(0.4, 2.6), Vector2(0.6, 1.8), 0.1); add_child(_dust)
		_drops = _droplets(120 if full else 40); add_child(_drops); _leaves = _leaf_wake(26 if full else 10); add_child(_leaves)
	_burst = FxKit.sparks(46, 0.55); _burst.one_shot = true; _burst.explosiveness = 0.95; add_child(_burst)
	_scrape = FxKit.sparks(60, 0.40); add_child(_scrape)
	Events.vehicle_reset.connect(func(v: Node3D) -> void: if v == car: clear_trails())
	Events.vehicle_impact.connect(func(v: Node3D, j: float) -> void:
		if v == car and j > 1.4: _burst.global_position = car.hit_point; _burst.amount_ratio = clampf(j / 9.0, 0.2, 1.0); _burst.restart())

static func _droplets(n: int) -> GPUParticles3D:
	var p := ParticleProcessMaterial.new(); p.direction = Vector3(0, 0.8, -0.6); p.spread = 32.0; p.initial_velocity_min = 2.0; p.initial_velocity_max = 6.0; p.gravity = Vector3(0, -9.8, 0); p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX; p.emission_box_extents = Vector3(0.85, 0.05, 0.15); p.scale_min = 0.5; p.scale_max = 1.4; p.particle_flag_align_y = true
	var q := QuadMesh.new(); q.size = Vector2(0.012, 0.075); var m := StandardMaterial3D.new(); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color(0.75, 0.80, 0.85, 0.34); m.roughness = 0.1; m.cull_mode = BaseMaterial3D.CULL_DISABLED; q.material = m
	return FxKit.system(n, 0.7, q, p)

static func _leaf_wake(n: int) -> GPUParticles3D:
	var p := ParticleProcessMaterial.new(); p.direction = Vector3(0, 0.7, 0.4); p.spread = 60.0; p.initial_velocity_min = 1.0; p.initial_velocity_max = 3.6; p.gravity = Vector3(0, -1.9, 0); p.damping_min = 0.8; p.damping_max = 1.6; p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX; p.emission_box_extents = Vector3(1.2, 0.05, 0.4); p.particle_flag_rotate_y = true; p.angle_min = -180.0; p.angle_max = 180.0; p.angular_velocity_min = -420.0; p.angular_velocity_max = 420.0
	p.turbulence_enabled = true; p.turbulence_noise_strength = 2.4; p.turbulence_noise_scale = 1.6; p.turbulence_influence_min = 0.1; p.turbulence_influence_max = 0.3; p.scale_min = 0.6; p.scale_max = 1.2; p.scale_curve = FxKit.curve([[0.0, 1.0], [0.85, 1.0], [1.0, 0.0]])
	var m := GroundCover._scatter(1, 0.0); m.surface_set_material(0, Materials._shader("litter", {"leaf_tex": Materials.tex("leaves")})); return FxKit.system(n, 1.9, m, p)

func _physics_process(_dt: float) -> void:
	if car == null: return
	var v := absf(car.speed); var gt := car.global_transform; var wet := car.wetness; var grass := false; var on_ground := false; var back := -gt.basis.z * signf(car.speed)
	for i in 4:
		var w := car.wheels[i]; var slide := w.contact and w.slide_speed > 1.8 and w.rho > 1.15 and w.surface != &"grass"
		on_ground = on_ground or w.contact; if w.contact and w.surface == &"grass": grass = true
		if slide:
			var p := w.point + w.normal * 0.012
			if _last[i] != Vector3.INF and _last[i].distance_to(p) > 0.22:
				if _last[i].distance_to(p) < 2.5: _mark(_last[i], p, w.normal, clampf((w.rho - 1.0) * 0.45, 0.12, 0.85) * (1.0 - 0.75 * wet))
				_last[i] = p
			elif _last[i] == Vector3.INF: _last[i] = p
		else: _last[i] = Vector3.INF
		if i < 2: continue
		var g := _smoke[i - 2]; g.emitting = slide and w.slide_speed > 3.5 and wet < 0.6; g.amount_ratio = clampf(w.slide_speed / 14.0, 0.25, 1.0)
		var s := _spray[i - 2]; s.emitting = w.contact and wet > 0.35 and v > 7.0 and w.surface != &"grass"; s.amount_ratio = clampf(v / 38.0, 0.12, 1.0); var tr := _tracks[i - 2]; tr.emitting = s.emitting
		if w.contact:
			g.global_position = w.point + Vector3(0, 0.18, 0); s.global_position = w.point + Vector3(0, 0.10, 0) + back * 0.35; tr.global_transform = Transform3D(gt.basis, w.point + w.normal * 0.016)
			(s.process_material as ParticleProcessMaterial).direction = (Vector3.UP + back * 0.9).normalized()
	_track_mat.set_shader_parameter("strength", clampf(wet, 0.0, 1.0) * 0.55)
	_scrape.emitting = car.scrape > 3.0; if _scrape.emitting: _scrape.global_position = car.hit_point; _scrape.amount_ratio = clampf(car.scrape / 25.0, 0.15, 1.0)
	if _streaks.is_empty(): return
	var glow := clampf((v - 14.0) / 22.0, 0.0, 1.0) * night; _streak_mat.set_shader_parameter("strength", glow * (0.9 if car.brake > 0.05 else 0.35))
	for i in 2:
		var m := Vector3(1.0 if i == 0 else -1.0, 1.0, 1.0); _streaks[i].global_transform = gt * Transform3D(Basis.IDENTITY, _lamp * m); _streaks[i].emitting = glow > 0.02
		_exhaust[i].global_position = gt * (_pipe * m); _exhaust[i].emitting = v < 12.0; (_exhaust[i].process_material as ParticleProcessMaterial).direction = (-gt.basis.z + Vector3.UP * 0.15).normalized(); _exhaust[i].amount_ratio = 0.35 + 0.65 * car.throttle
	var tail := gt * Vector3(0, 0.12, -2.2); _drops.emitting = on_ground and wet > 0.35 and v > 9.0; _drops.global_transform = Transform3D(gt.basis, tail); _drops.amount_ratio = clampf(v / 40.0, 0.1, 1.0)
	_dust.emitting = grass and v > 6.0 and wet < 0.6; _dust.global_position = tail; _leaves.emitting = on_ground and v > 11.0 and (wet < 0.5 or grass); _leaves.global_transform = Transform3D(gt.basis, tail); _leaves.amount_ratio = 1.0 if grass else 0.35

func _mark(a: Vector3, b: Vector3, n: Vector3, alpha: float) -> void:
	var d := b - a; var len := d.length(); var f := d / len; var r := n.cross(f).normalized()
	_mm.set_instance_transform(_next, Transform3D(Basis(r * _tread, n, f * (len + 0.04)), (a + b) * 0.5)); _mm.set_instance_color(_next, Color(1, 1, 1, alpha)); _next = (_next + 1) % MARKS

## Called after a reset or respawn, so ribbons do not stretch across the map.
func clear_trails() -> void:
	for t in _streaks + _tracks: t.clear()
