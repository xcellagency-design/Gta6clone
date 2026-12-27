class_name VehicleFx
extends Node3D
## Tyre marks, tyre smoke and wet-road spray for one vehicle.

const MARKS := 900
var car: VehicleController
var _mm := MultiMesh.new()
var _next := 0
var _last: Array[Vector3] = [Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF]
var _smoke: Array[GPUParticles3D] = []
var _spray: Array[GPUParticles3D] = []

func setup(c: VehicleController) -> void:
	car = c; top_level = true; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var q := PlaneMesh.new(); q.size = Vector2(1, 1)
	var m := StandardMaterial3D.new(); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.vertex_color_use_as_albedo = true; m.albedo_color = Color(1, 1, 1, 1); m.roughness = 0.75; m.render_priority = 2; q.material = m
	_mm.transform_format = MultiMesh.TRANSFORM_3D; _mm.use_colors = true; _mm.mesh = q; _mm.instance_count = MARKS
	for i in MARKS: _mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	var mi := MultiMeshInstance3D.new(); mi.multimesh = _mm; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.custom_aabb = AABB(Vector3(-4000, -200, -4000), Vector3(8000, 400, 8000)); add_child(mi)
	for i in 2:
		_smoke.append(_puff(Color(0.72, 0.72, 0.74, 0.17), 0.6, 2.2, 1.1, 36)); _spray.append(_puff(Color(0.55, 0.58, 0.62, 0.10), 0.35, 1.5, 0.55, 40))

func _puff(col: Color, s0: float, s1: float, life: float, n: int) -> GPUParticles3D:
	var g := GPUParticles3D.new(); g.amount = n; g.lifetime = life; g.emitting = false; g.local_coords = false; g.visibility_aabb = AABB(Vector3(-12, -3, -12), Vector3(24, 9, 24))
	var p := ParticleProcessMaterial.new(); p.direction = Vector3(0, 1, 0); p.spread = 38.0; p.initial_velocity_min = 0.6; p.initial_velocity_max = 2.0; p.gravity = Vector3(0, 0.5, 0); p.damping_min = 1.0; p.damping_max = 2.0; p.scale_min = 0.7; p.scale_max = 1.3
	var c := Curve.new(); c.add_point(Vector2(0, s0 / s1)); c.add_point(Vector2(1, 1)); var ct := CurveTexture.new(); ct.curve = c; p.scale_curve = ct
	var gr := Gradient.new(); gr.set_color(0, Color(1, 1, 1, 1)); gr.set_color(1, Color(1, 1, 1, 0)); var gt := GradientTexture1D.new(); gt.gradient = gr; p.color_ramp = gt; g.process_material = p
	var q := QuadMesh.new(); q.size = Vector2.ONE * s1
	var m := StandardMaterial3D.new(); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.vertex_color_use_as_albedo = true; m.albedo_color = col; m.albedo_texture = _blob(); m.roughness = 1.0; m.metallic_specular = 0.0; m.proximity_fade_enabled = true; m.proximity_fade_distance = 0.6; q.material = m; g.draw_pass_1 = q
	add_child(g); return g

static var _tex: GradientTexture2D
static func _blob() -> Texture2D:
	if _tex == null:
		var g := Gradient.new(); g.set_color(0, Color(1, 1, 1, 1)); g.set_color(1, Color(1, 1, 1, 0)); g.add_point(0.5, Color(1, 1, 1, 0.35))
		_tex = GradientTexture2D.new(); _tex.gradient = g; _tex.fill = GradientTexture2D.FILL_RADIAL; _tex.fill_from = Vector2(0.5, 0.5); _tex.fill_to = Vector2(0.5, 0.0); _tex.width = 64; _tex.height = 64
	return _tex

func _physics_process(_dt: float) -> void:
	if car == null: return
	for i in 4:
		var w := car.wheels[i]; var slide := w.contact and w.slide_speed > 1.8 and w.rho > 1.15 and w.surface != &"grass"
		if slide:
			var p := w.point + w.normal * 0.012
			if _last[i] != Vector3.INF and _last[i].distance_to(p) > 0.22:
				if _last[i].distance_to(p) < 2.5: _mark(_last[i], p, w.normal, clampf((w.rho - 1.0) * 0.35, 0.08, 0.6) * (1.0 - 0.75 * car.wetness))
				_last[i] = p
			elif _last[i] == Vector3.INF: _last[i] = p
		else: _last[i] = Vector3.INF
		if i >= 2:
			var g := _smoke[i - 2]; g.emitting = slide and w.slide_speed > 4.0 and car.wetness < 0.6; var s := _spray[i - 2]; s.emitting = w.contact and car.wetness > 0.35 and absf(car.speed) > 9.0
			if w.contact: g.global_position = w.point + Vector3(0, 0.15, 0); s.global_position = w.point + Vector3(0, 0.1, 0) - car.global_transform.basis.z * 0.3; s.amount_ratio = clampf(absf(car.speed) / 40.0, 0.1, 1.0)

func _mark(a: Vector3, b: Vector3, n: Vector3, alpha: float) -> void:
	var d := b - a; var len := d.length(); var f := d / len; var r := n.cross(f).normalized()
	_mm.set_instance_transform(_next, Transform3D(Basis(r * 0.19, n, f * (len + 0.04)), (a + b) * 0.5)); _mm.set_instance_color(_next, Color(0.006, 0.006, 0.007, alpha)); _next = (_next + 1) % MARKS
