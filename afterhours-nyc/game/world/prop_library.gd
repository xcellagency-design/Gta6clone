class_name PropLibrary
extends RefCounted
## Street furniture, trees and parked cars. Each source .glb is merged to one mesh per material
## and drawn with one MultiMesh per cell and kind.

const CARS := ["street_sedan", "street_suv", "street_hatch", "street_van"]
const PAINT := ["#c9cbcc", "#1b1d20", "#7e8387", "#e6e5df", "#37404a", "#5a0f14", "#203a5c", "#8a8173", "#0f1113", "#a9adaf", "#2f4a3b", "#6d7479", "#e2e4e4", "#3b2a22", "#24303a", "#95322a"]
const RANGE := {"tree": 0.0, "lamp": 330.0, "pole": 330.0, "pole_lamp": 330.0, "signal": 330.0, "car": 210.0, "stop": 170.0, "hydrant": 90.0, "bench": 120.0, "mailbox": 120.0, "bus_stop": 230.0,
	"stoop": 130.0, "porch": 230.0, "chimney": 330.0, "pipe": 70.0, "gutter": 110.0, "hvac": 250.0, "vent": 130.0, "cond": 90.0, "meter": 50.0, "bin": 110.0, "fence": 170.0, "awning": 230.0, "manhole": 45.0, "drain": 45.0, "shrub": 140.0, "cornice": 150.0, "coping": 230.0, "canopy": 170.0, "porch_deep": 230.0}
const PAIRED := ["stoop", "fence"]                      # two meshes, chosen by variant
const TINTS := {"canopy": ["#1c2c4a", "#5b1a1c", "#1d3a2c", "#2a2a2c", "#4a4038", "#1f3440", "#3a1f2a", "#6b5a3c"], "awning": ["#5b1a1c", "#1d3a2c", "#1c2c4a", "#6b5a3c", "#2a2a2c", "#7a3418", "#3c4a50", "#8a7f6a"], "bin": ["#1f3d2b", "#1d2f52", "#3a3c3e"], "car": PAINT}
const CASTS := ["tree", "car", "bus_stop", "pole", "pole_lamp", "lamp", "porch", "awning", "chimney", "hvac", "fence", "shrub", "bin", "cond", "stoop", "canopy", "porch_deep", "cornice"]
static var _shared: PropLibrary
static var quality_range := 1.0

var _mesh := {}

static func shared() -> PropLibrary:
	if _shared == null: _shared = PropLibrary.new()
	return _shared

## Merge every mesh under a scene into one ArrayMesh with one surface per material name.
static func merge(scene: PackedScene) -> ArrayMesh:
	var root := scene.instantiate(); var by := {}
	_gather(root, Transform3D.IDENTITY, by)
	var out := ArrayMesh.new()
	for n in by:
		var st: SurfaceTool = by[n]; st.commit(out); out.surface_set_material(out.get_surface_count() - 1, Materials.world(n))
	root.free()
	return out

static func _gather(n: Node, t: Transform3D, by: Dictionary) -> void:
	if n is Node3D: t = t * n.transform
	if n is MeshInstance3D:
		for i in n.mesh.get_surface_count():
			var m: Material = n.mesh.surface_get_material(i); var name: String = m.resource_name if m else "trim"
			if not by.has(name): by[name] = SurfaceTool.new(); by[name].begin(Mesh.PRIMITIVE_TRIANGLES)
			by[name].append_from(n.mesh, i, t)
	for c in n.get_children(): _gather(c, t, by)

func mesh(id: String) -> ArrayMesh:
	if not _mesh.has(id):
		var dir := "vehicles" if id.begins_with("street_") else "props"
		_mesh[id] = merge(load("res://assets/%s/%s.glb" % [dir, id]))
	return _mesh[id]

func preload_all() -> void:
	for k in RANGE:
		if k == "tree":
			for i in 4: mesh("tree%d" % i)
		elif k == "car":
			for c in CARS: mesh(c)
		elif k in PAIRED: mesh(k + "0"); mesh(k + "1")
		else: mesh(k)

func populate(parent: Node3D, kind: String, rows: PackedFloat32Array) -> void:
	var groups := {}
	for i in range(0, rows.size(), 6):
		var v := int(rows[i + 5]); var id := kind
		if kind == "tree": id = "tree%d" % (v % 4)
		elif kind == "car": id = CARS[v % 4]
		elif kind in PAIRED: id = kind + str(v % 2)
		if not groups.has(id): groups[id] = PackedInt32Array()
		groups[id].append(i)
	for id in groups:
		var list: PackedInt32Array = groups[id]; var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = TINTS.has(kind); mm.use_custom_data = kind == "signal"; mm.mesh = mesh(id); mm.instance_count = list.size()
		for k in list.size():
			var i := list[k]; var s := rows[i + 4]; var sc := Vector3.ONE
			match kind:
				"tree", "shrub": sc *= s
				"gutter", "awning", "cornice", "coping": sc.x = s   # one-metre lengths stretched to fit
				"pipe": sc.y = s
			mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, rows[i + 3]) * Basis.from_scale(sc), Vector3(rows[i], rows[i + 1], rows[i + 2])))
			if TINTS.has(kind): var pal: Array = TINTS[kind]; mm.set_instance_color(k, Color(pal[(int(rows[i + 5]) >> (2 if kind == "car" else 0)) % pal.size()]).srgb_to_linear())
			elif kind == "signal": mm.set_instance_custom_data(k, Color(rows[i + 5], 0, 0, 0))
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.name = id
		var r: float = RANGE.get(kind, 200.0) * quality_range
		if r > 0.0: mi.visibility_range_end = r + 90.0  # measured from the cell centre, so add its half diagonal
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind in CASTS else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
	if kind == "lamp" or kind == "pole_lamp": _pools(parent, kind, rows)

const HEAD := {"lamp": Vector3(0, 8.55, 2.6), "pole_lamp": Vector3(0, 8.1, 2.2)}
static var _pool_mesh: Mesh
func _pools(parent: Node3D, kind: String, rows: PackedFloat32Array) -> void:
	if _pool_mesh == null:
		var p := PlaneMesh.new(); p.size = Vector2(26, 26); p.material = Materials._shader("pool"); _pool_mesh = p
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = _pool_mesh; mm.instance_count = rows.size() / 6
	for k in mm.instance_count:
		var i := k * 6; var b := Basis(Vector3.UP, rows[i + 3]); var h: Vector3 = HEAD[kind]
		mm.set_instance_transform(k, Transform3D(b, Vector3(rows[i], rows[i + 1] + 0.10, rows[i + 2]) + b * Vector3(0, 0, h.z + 1.0)))
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.visibility_range_begin = 0.0; mi.visibility_range_end = 420.0; parent.add_child(mi)
