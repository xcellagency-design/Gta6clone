class_name PeopleView
extends Node3D
## Draws Pedestrians: two MultiMeshes per body type, detailed close by and light further away.

const SHOULDER := [0.180, 0.158, 0.184, 0.158, 0.180]  # as in tools/blender/build_people.py
const HEIGHT := [0.99, 0.93, 1.01, 0.935, 0.975]
const TOPS := ["#23272e", "#4a4f55", "#2f3b2f", "#5c2a27", "#8b8478", "#1d2b45", "#6b5a44", "#a8a49a", "#3b2f3f", "#7c3b22", "#15161a", "#54606b", "#c2bda9", "#2c4a52"]
const NEAR := 26.0
var people: Pedestrians
var _near: Array[MultiMesh] = []
var _far: Array[MultiMesh] = []

func setup(p: Pedestrians) -> void:
	people = p; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for i in Pedestrians.MODELS:
		var m := Materials._shader("ped", {"noise_tex": Materials.tex("noise"), "shoulder": SHOULDER[i]})
		_near.append(_add("person%d" % i, m)); _far.append(_add("person%d_far" % i, m))

func _add(id: String, m: Material) -> MultiMesh:
	var s: Node = load("res://assets/people/%s.glb" % id).instantiate(); var src: Mesh = s.find_children("*", "MeshInstance3D", true, false)[0].mesh; s.free()
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.use_custom_data = true; mm.mesh = src; mm.instance_count = 40; mm.visible_instance_count = 0; mm.custom_aabb = AABB(Vector3(-3000, -100, -3000), Vector3(6000, 300, 6000))
	var n := MultiMeshInstance3D.new(); n.multimesh = mm; n.material_override = m; add_child(n); return mm

func _process(_dt: float) -> void:
	var f := Engine.get_physics_interpolation_fraction(); var cam := people.camera; var eye := cam.global_position; var fwd := -cam.global_basis.z; var a := [0, 0, 0, 0, 0]; var b := [0, 0, 0, 0, 0]
	for p in people.people:
		var t := p.xf_prev.interpolate_with(p.xf, f); var q := t.origin - eye
		if q.dot(fwd) < -8.0: continue
		var close := q.length_squared() < NEAR * NEAR; var mm := _near[p.model] if close else _far[p.model]; var k: int = a[p.model] if close else b[p.model]
		if close: a[p.model] += 1
		else: b[p.model] += 1
		var pose := 3.0 if p.tilt > 0.05 else 2.0 if p.umbrella and people.rain > 0.2 else 1.0 if p.phone and p.state != Pedestrians.DODGE else 0.0
		mm.set_instance_transform(k, t.scaled_local(Vector3.ONE * (HEIGHT[p.model] + (p.seed - 0.5) * 0.09))); mm.set_instance_color(k, Color(TOPS[p.tint % TOPS.size()]).srgb_to_linear()); mm.set_instance_custom_data(k, Color(p.phase, p.amp, p.seed, pose))
	for i in Pedestrians.MODELS: _near[i].visible_instance_count = a[i]; _far[i].visible_instance_count = b[i]
