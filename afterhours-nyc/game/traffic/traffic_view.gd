class_name TrafficView
extends Node3D
## Draws Traffic: one MultiMesh per car type, real headlights for the nearest cars, painted light on
## the road for the rest, and the sound of tyres and horns.

const WHEEL := [0.33, 0.36, 0.31, 0.35]
const LIGHTS := [2, 4, 7]
var traffic: Traffic
var _mm: Array[MultiMesh] = []
var _beam := MultiMesh.new()
var _lights: Array[SpotLight3D] = []
var _noise: Array[AudioStreamPlayer3D] = []
var _horns: Array[AudioStreamPlayer3D] = []
var _horn_i := 0

func setup(t: Traffic) -> void:
	traffic = t; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for i in PropLibrary.CARS.size():
		var m: ArrayMesh = PropLibrary.shared().mesh(PropLibrary.CARS[i]).duplicate(); var d: Array = Traffic.TYPES[i]
		for s in m.get_surface_count(): var o := _material(PropLibrary.shared().mesh(PropLibrary.CARS[i]).surface_get_material(s), i, d); if o: m.surface_set_material(s, o)
		_mm.append(_add(m, true))
	var p := PlaneMesh.new(); p.size = Vector2(9, 17); p.orientation = PlaneMesh.FACE_Y; p.material = Materials._shader("beam"); _beam = _add(p, false)
	for i in LIGHTS[Settings.get_value("quality")]:
		var l := SpotLight3D.new(); l.spot_range = 36.0; l.spot_angle = 40.0; l.spot_angle_attenuation = 0.55; l.spot_attenuation = 1.4; l.light_color = Color(1.0, 0.94, 0.84); l.light_volumetric_fog_energy = 0.4; l.light_specular = 0.6; l.visible = false; add_child(l); _lights.append(l)
	for i in 4: _noise.append(_player("road", true, 7.0)); _horns.append(_player("horn", false, 16.0))
	t.honk.connect(func(c: Traffic.Car) -> void: _sound("horn", c.xf.origin, [0.92, 1.0, 1.08, 0.82][c.type]))
	t.crashed.connect(func(c: Traffic.Car, v: float) -> void: _sound("impact_heavy" if v > 6.0 else "impact_light", c.xf.origin, 1.0))

static func _material(was: Material, i: int, d: Array) -> Material:
	var w := {"axle": d[4] * 0.5, "radius": WHEEL[i], "inner": d[1] * 0.5 - 0.27}
	if was == Materials.world("tire"): w.merge({"color": Vector3(0.022, 0.022, 0.023), "tread": true}); return Materials._shader("traffic_wheel", w)
	if was == Materials.world("rim"): w.merge({"color": Vector3(0.42, 0.43, 0.45), "rough": 0.32, "metal": 0.9}); return Materials._shader("traffic_wheel", w)
	if was == Materials.world("trim"): w.merge({"color": Vector3(0.018, 0.018, 0.02), "rough": 0.75}); return Materials._shader("traffic_wheel", w)
	if was == Materials.world("headlight"): return Materials._shader("traffic_lens", {"half_width": d[1] * 0.5})
	if was == Materials.world("taillight"): return Materials._shader("traffic_lens", {"tail": true, "half_width": d[1] * 0.5})
	return null

func _add(m: Mesh, solid: bool) -> MultiMesh:
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.use_custom_data = solid; mm.mesh = m; mm.instance_count = Traffic.COUNT[3] + 2; mm.visible_instance_count = 0; mm.custom_aabb = AABB(Vector3(-3000, -100, -3000), Vector3(6000, 300, 6000))
	var n := MultiMeshInstance3D.new(); n.multimesh = mm; n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if solid else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(n); return mm

func _player(n: String, loop: bool, size: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new(); p.stream = VehicleAudio.stream(n, loop); p.unit_size = size; p.max_distance = 140.0; p.attenuation_filter_cutoff_hz = 9000.0; add_child(p); return p

func _sound(n: String, at: Vector3, pitch: float) -> void:
	var p := _horns[_horn_i]; _horn_i = (_horn_i + 1) % _horns.size(); p.stream = VehicleAudio.stream(n); p.position = at + Vector3.UP; p.pitch_scale = pitch; p.play()

static func indicator(c: Traffic.Car) -> float:
	if c.state == Traffic.LOOSE: return 2.0
	if c.side_to != 0.0: return signf(c.side_to)
	if c.s < c.leg.turn_len: return c.leg.turn
	return c.next.turn if c.next and c.leg.length - c.s < 42.0 else 0.0

func _process(dt: float) -> void:
	var f := Engine.get_physics_interpolation_fraction(); var n := [0, 0, 0, 0]; var cam := traffic.camera; var eye := cam.global_position; var fwd := -cam.global_basis.z; var near := []; var dark := traffic.night > 0.25
	for c in traffic.cars:
		var t := c.xf_prev.interpolate_with(c.xf, f); var q := t.origin - eye; var d := q.length()
		if q.dot(fwd) < -28.0: continue
		var mm := _mm[c.type]; var k: int = n[c.type]; n[c.type] += 1; mm.set_instance_transform(k, t); mm.set_instance_color(k, Color(PropLibrary.PAINT[c.tint]).srgb_to_linear()); mm.set_instance_custom_data(k, Color(c.roll, c.steer, 1.0 if c.braking() else 0.0, indicator(c))); near.append([d - q.dot(fwd) * 0.3, c, t])
	for i in 4: _mm[i].visible_instance_count = n[i]
	near.sort_custom(func(a, b): return a[0] < b[0]); var b := 0
	for i in _lights.size():
		var l := _lights[i]; l.visible = dark and i < near.size() and near[i][1].state == Traffic.DRIVE
		if l.visible: var t: Transform3D = near[i][2]; l.global_transform = Transform3D(t.basis * Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -0.075), t * Vector3(0, 0.68, Traffic.TYPES[near[i][1].type][0] * 0.5 + 0.02)); l.light_energy = 7.5 * traffic.night * smoothstep(110.0, 70.0, near[i][0])
	if dark:
		for i in near.size():
			var c: Traffic.Car = near[i][1]
			if c.state != Traffic.DRIVE: continue
			var fade := 1.0 if i >= _lights.size() else smoothstep(70.0, 110.0, near[i][0])
			if fade > 0.01: _beam.set_instance_transform(b, near[i][2] * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.07, Traffic.TYPES[c.type][0] * 0.5 + 8.2))); _beam.set_instance_color(b, Color(fade, 0, 0)); b += 1
	_beam.visible_instance_count = b
	for i in _noise.size():
		var p := _noise[i]; var c: Traffic.Car = near[i][1] if i < near.size() else null; var v := c.v if c else 0.0
		p.volume_db = lerpf(p.volume_db, linear_to_db(clampf(v / 14.0, 0.0001, 1.0)) - 5.0, minf(1.0, dt * 6.0))
		if c: p.position = near[i][2].origin; p.pitch_scale = lerpf(p.pitch_scale, 0.75 + v * 0.035, minf(1.0, dt * 6.0))
		if v > 0.5 and not p.playing: p.play(randf() * 0.5)
		elif p.volume_db < -45.0 and p.playing: p.stop()
