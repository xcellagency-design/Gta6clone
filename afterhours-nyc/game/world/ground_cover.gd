class_name GroundCover
extends Node3D
## Grass blades and fallen leaves around the camera. Worker threads scatter instances over the
## ground triangles of nearby cells; each 32 m tile becomes one MultiMesh, faded out by distance.

const TILE := 32.0
const SPECS := {  # instances per square metre, for medium and high quality
	"grass": [11.0, 17.0], "leaves": [0.05, 0.08], "drift": [0.10, 0.14]}
var streamer: WorldStreamer
var reach := 0.0
var density := 0
var _cells := {}        # cell key -> Array of nodes, or null while a job runs
var _tasks: Array = []
var _ready_tiles: Array = []
var _lock := Mutex.new()
var _timer := 0.0
var _mesh := {}
var instances := 0

func setup(s: WorldStreamer) -> void:
	streamer = s; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mesh = {"grass": _tuft(), "leaves": _scatter(5, 0.55), "drift": _scatter(9, 0.40)}
	for k in _mesh: _mesh[k].surface_set_material(0, Materials.pbr("grass") if k == "grass" else Materials._shader("litter", {"leaf_tex": Materials.tex("leaves")}))
	s.cell_unloaded.connect(_drop); apply_quality()

func apply_quality() -> void:
	var q: int = Settings.get_value("quality"); reach = [0.0, 20.0, 34.0][q]; density = maxi(0, q - 1)
	for k in _cells.keys(): _drop(k)
	_mesh.grass.surface_get_material(0).set_shader_parameter("reach", reach)

func _drop(k: Vector2i) -> void:
	if _cells.get(k) != null:
		for n in _cells[k]: instances -= n.multimesh.instance_count; n.queue_free()
	_cells.erase(k)

func update(cam: Vector3, dt: float) -> void:
	_lock.lock(); var item = _ready_tiles.pop_front() if _ready_tiles else null; _lock.unlock()
	if item: _place(item)
	_timer -= dt
	if _timer > 0.0 or reach <= 0.0: return
	_timer = 0.2; var p := Vector2(cam.x, cam.z)
	for t in _tasks.duplicate(): if WorkerThreadPool.is_task_completed(t): WorkerThreadPool.wait_for_task_completion(t); _tasks.erase(t)
	for k in _cells.keys():
		var c: WorldStreamer.Cell = streamer.cells[k]
		if WorldStreamer._rect_dist(c.rect, p) > reach + 90.0 and _cells[k] != null: _drop(k)
	if _tasks.size() >= 2: return
	var best = null; var bd := reach + 45.0
	for c: WorldStreamer.Cell in streamer.cells.values():
		if c.state != WorldStreamer.READY or _cells.has(c.key) or c.cover.is_empty(): continue
		var d := WorldStreamer._rect_dist(c.rect, p)
		if d < bd: bd = d; best = c
	if best == null: return
	_cells[best.key] = null; var key: Vector2i = best.key; var src: Dictionary = best.cover; var q := density
	_tasks.append(WorkerThreadPool.add_task(func() -> void:
		var tiles := scatter(key, src, q); _lock.lock(); _ready_tiles.append_array(tiles); _ready_tiles.append([key, "", Vector2i.ZERO, null]); _lock.unlock(), false, "ground cover"))

func _place(it: Array) -> void:
	if not _cells.has(it[0]) or streamer.cells[it[0]].state != WorldStreamer.READY: return
	if _cells[it[0]] == null: _cells[it[0]] = []
	if it[3] == null: return
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = _mesh[it[1]]; mm.instance_count = it[3].size() / 12; mm.buffer = it[3]
	var n := MultiMeshInstance3D.new(); n.multimesh = mm; n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; var o := Vector3(it[0].x, 0, it[0].y) * streamer.cell_size; n.position = o
	n.visibility_range_end = (reach if it[1] == "grass" else reach * 0.8) + TILE * 0.72; add_child(n); _cells[it[0]].append(n); instances += mm.instance_count

## Runs on a worker thread. Returns [cell key, kind, tile, transform buffer] per filled tile.
static func scatter(key: Vector2i, src: Dictionary, q: int) -> Array:
	var rng := RandomNumberGenerator.new(); rng.seed = hash(key); var tiles := {}
	for job in [["grass", src.grass], ["drift", src.grass], ["leaves", src.paved]]:
		var kind: String = job[0]; var per: float = SPECS[kind][q]
		for m in job[1]:
			var v: PackedVector3Array = m[0]; var idx: PackedInt32Array = m[1]
			for i in range(0, idx.size(), 3):
				var a := v[idx[i]]; var e := v[idx[i + 1]] - a; var f := v[idx[i + 2]] - a; var n := e.cross(f); var area := n.length() * 0.5
				if area < 1e-5: continue
				n = n / (area * 2.0); if n.y < 0.0: n = -n
				var count := int(area * per + rng.randf())
				for j in count:
					var r := rng.randf(); var s := rng.randf()
					if r + s > 1.0: r = 1.0 - r; s = 1.0 - s
					var p := a + e * r + f * s
					if kind != "grass" and sin(p.x * 0.23 + key.x * 7.0) + sin(p.z * 0.31 + p.x * 0.11) + rng.randf() * 1.4 < 0.7: continue  # leaves collect in patches
					var t := Vector2i(int(p.x / TILE), int(p.z / TILE)); var k := [kind, t]
					if not tiles.has(k): tiles[k] = PackedFloat32Array()
					var y := rng.randf() * TAU; var c := cos(y); var w := sin(y); var z := rng.randf_range(0.75, 1.3); var hh := z * rng.randf_range(0.7, 1.35) if kind == "grass" else 1.0
					var bx := Vector3(c, -(n.x * c + n.z * -w) / n.y, -w) * z; var bz := Vector3(w, -(n.x * w + n.z * c) / n.y, c) * z  # lie on the slope
					tiles[k].append_array(PackedFloat32Array([bx.x, 0.0, bz.x, p.x, bx.y, hh, bz.y, p.y, bx.z, 0.0, bz.z, p.z]))
	var out := []
	for k in tiles: out.append([key, k[0], k[1], tiles[k]])
	return out

static func _tuft() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var r := RandomNumberGenerator.new(); r.seed = 5
	for i in 30:
		var a := r.randf() * TAU; var d := sqrt(r.randf()) * 0.20; var o := Vector3(cos(a) * d, -0.01, sin(a) * d); var y := r.randf() * TAU; var side := Vector3(cos(y), 0, sin(y)) * r.randf_range(0.004, 0.0075); var h := r.randf_range(0.05, 0.115); var lean := Vector3(sin(y), 0, -cos(y)) * h * r.randf_range(0.1, 0.75); var tone := r.randf()
		var up := (Vector3.UP * 1.6 + lean.normalized() * 0.5).normalized(); var p := [o - side, o + side, o + lean + Vector3(0, h, 0)]
		for k in 3: st.set_normal(up); st.set_uv(Vector2(tone, 1.0 if k == 2 else 0.0)); st.add_vertex(p[k])
	return st.commit()

static func _scatter(n: int, spread: float) -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var r := RandomNumberGenerator.new(); r.seed = 11 + n
	for i in n:
		var o := Vector3(r.randf_range(-spread, spread), r.randf_range(0.006, 0.02), r.randf_range(-spread, spread)); var b := Basis(Vector3.UP, r.randf() * TAU) * Basis(Vector3.RIGHT, r.randf_range(-0.35, 0.35)) * Basis(Vector3.BACK, r.randf_range(-0.35, 0.35)); var s := r.randf_range(0.035, 0.065); var tone := r.randf()
		for k in [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]]: st.set_normal(Vector3.UP); st.set_uv(Vector2(k[0], k[1]) * 0.5 + Vector2(0.5, 0.5)); st.set_uv2(Vector2(tone, i)); st.add_vertex(o + b * Vector3(k[0] * s, absf(k[0] * k[1]) * s * 0.12, k[1] * s))
	return st.commit()

func _exit_tree() -> void:
	for t in _tasks: WorkerThreadPool.wait_for_task_completion(t)
