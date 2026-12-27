class_name WorldStreamer
extends Node3D
## Streams AHC1 cells around a moving focus. Order of importance: collision and road surface
## first, then buildings, then props. A whole-area collider and terrain skin stay resident, so a
## late cell can look plain but can never drop the car through the ground.

signal cell_ready(key: Vector2i)
signal cell_unloaded(key: Vector2i)

enum { FAR, QUEUED, LOADING, BUILDING, READY }
const NAMES := ["far", "queued", "loading", "building", "ready"]

class Cell:
	var key := Vector2i.ZERO
	var rect := Rect2()
	var state := FAR
	var priority := INF
	var data := {}
	var steps: Array = []
	var node: Node3D
	var has_collision := false
	var far_node: Node3D
	var t_request := 0
	var task := -1
	var unwanted_since := 0
	var bytes := 0
	var cover := {}  # triangles that grass and fallen leaves grow on, see GroundCover

var area := ""
var manifest := {}
var graph: RoadGraph
var terrain: AreaTerrain
var props: PropLibrary
var cells := {}
var visuals := true
var cell_size := 128.0

# tuning
var view_radius := 330.0
var margin_m := 90.0
var hysteresis_m := 72.0
var max_jobs := 3
var budget_ms := 2.0

# focus
var focus := Vector3.ZERO
var focus_vel := Vector3.ZERO

# measurements
var stats := {"loaded": 0, "queued": 0, "loading": 0, "building": 0, "unloaded_total": 0, "loaded_total": 0, "bytes": 0, "p50_ms": 0.0, "p95_ms": 0.0, "required_m": 0.0, "nearest_missing_m": 0.0, "step_ms": 0.0, "worst_step_ms": 0.0, "fallback_ticks": 0, "worst_step": ""}
var _lat := PackedFloat32Array()
var _lat_i := 0
var _mutex := Mutex.new()
var _done: Array = []
var _plan_timer := 0.0
var _jobs := 0
var _dir := ""
var _predicted := {}

func setup(area_id: String, with_visuals := true, data_dir := "") -> bool:
	area = area_id; visuals = with_visuals
	_dir = data_dir if data_dir else "res://data/world/%s" % area
	manifest = VehicleSpec.read_json(_dir.path_join("manifest.json"))
	if manifest.is_empty(): return false
	cell_size = manifest.cell
	graph = RoadGraph.load_area(area)
	terrain = AreaTerrain.new(); terrain.name = "Terrain"; add_child(terrain)
	terrain.build(_dir, manifest, visuals)
	if visuals: props = PropLibrary.shared()
	for k in manifest.cells:
		var s: PackedStringArray = k.split("_"); var c := Cell.new(); c.key = Vector2i(int(s[0]), int(s[1]))
		c.rect = Rect2(Vector2(c.key) * cell_size, Vector2.ONE * cell_size); c.bytes = int(manifest.cells[k]); cells[c.key] = c
	if visuals: _load_far()
	return true

func _load_far() -> void:
	for c: Cell in cells.values():
		var p := _dir.path_join("f_%d_%d.cell" % [c.key.x, c.key.y])
		if not FileAccess.file_exists(p): continue
		var d := CellFile.parse(p)
		if d.has("error"): push_error(d.error); continue
		c.far_node = Node3D.new(); c.far_node.position = _origin(c.key); add_child(c.far_node)
		for m in d.meshes:
			var mi := MeshInstance3D.new(); var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m.arrays); am.surface_set_material(0, Materials.world(m.name, true)); mi.mesh = am
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; c.far_node.add_child(mi)

func _origin(k: Vector2i) -> Vector3: return Vector3(k.x * cell_size, 0, k.y * cell_size)
func key_at(p: Vector3) -> Vector2i: return Vector2i(floori(p.x / cell_size), floori(p.z / cell_size))

func set_focus(p: Vector3, v: Vector3) -> void: focus = p; focus_vel = v

## Cells must be drivable this far ahead: speed x measured latency, plus a fixed margin.
func required_distance() -> float:
	return focus_vel.length() * maxf(stats.p95_ms, 60.0) / 1000.0 + margin_m

func _physics_process(_dt: float) -> void:
	var c: Cell = cells.get(key_at(focus))
	if c and not c.has_collision: stats.fallback_ticks += 1

func _process(dt: float) -> void:
	_plan_timer -= dt
	if _plan_timer <= 0.0: _plan_timer = 0.1; plan()
	_collect()
	_build(budget_ms)

## Decide what should be resident and start loads, nearest arrival time first.
func plan() -> void:
	var now := Time.get_ticks_msec(); var f := Vector2(focus.x, focus.z); var v := Vector2(focus_vel.x, focus_vel.z); var sp := v.length()
	var need := required_distance(); stats.required_m = need
	_predicted.clear()
	if sp > 6.0 and graph:
		# travel distance to each cell over every branch, not just straight ahead
		for q in graph.reachable(f, v / sp, maxf(need, minf(sp * 9.0, 620.0))):
			var k := Vector2i(floori(q[0].x / cell_size), floori(q[0].y / cell_size))
			if q[1] < _predicted.get(k, INF): _predicted[k] = q[1]
	var queue: Array[Cell] = []; var missing := INF
	var n := [0, 0, 0, 0, 0]; var bytes := 0
	for c: Cell in cells.values():
		var d := _rect_dist(c.rect, f); var eff := d
		if _predicted.has(c.key): eff = minf(eff, _predicted[c.key] * 0.7)
		if sp > 6.0: eff -= clampf((c.rect.get_center() - f).normalized().dot(v / sp), -0.5, 1.0) * minf(sp * 1.5, 70.0)
		var want := d < view_radius or (_predicted.has(c.key))
		if want:
			c.unwanted_since = 0; c.priority = eff
			if c.state == FAR: c.state = QUEUED; c.t_request = now
			if c.state == QUEUED: queue.append(c)
		elif c.state != FAR and d > view_radius + hysteresis_m:
			if c.unwanted_since == 0: c.unwanted_since = now
			elif now - c.unwanted_since > 1500 and c.state != LOADING: _unload(c)
		if not c.has_collision: missing = minf(missing, d)
		n[c.state] += 1
		if c.state >= BUILDING: bytes += int(c.data.get("raw_size", 0))
	queue.sort_custom(func(a: Cell, b: Cell) -> bool: return a.priority < b.priority)
	for c in queue:
		if _jobs >= max_jobs: break
		_jobs += 1; c.state = LOADING
		var path := _dir.path_join("c_%d_%d.cell" % [c.key.x, c.key.y]); var key := c.key
		c.task = WorkerThreadPool.add_task(func() -> void:
			var d := CellFile.parse(path)
			_mutex.lock(); _done.append([key, d]); _mutex.unlock(), false, "cell")
	stats.queued = n[QUEUED]; stats.loading = n[LOADING]; stats.building = n[BUILDING]; stats.loaded = n[READY]; stats.bytes = bytes; stats.nearest_missing_m = missing if missing < INF else 0.0

static func _rect_dist(r: Rect2, p: Vector2) -> float: return p.distance_to(p.clamp(r.position, r.end))

func _collect() -> void:
	_mutex.lock(); var got := _done; _done = []; _mutex.unlock()
	for g in got:
		var c: Cell = cells[g[0]]
		WorkerThreadPool.wait_for_task_completion(c.task); c.task = -1; _jobs -= 1
		if g[1].has("error"): push_error(g[1].error); c.state = FAR; continue
		c.data = g[1]; c.state = BUILDING; c.node = Node3D.new(); c.node.name = "Cell_%d_%d" % [c.key.x, c.key.y]; c.node.position = _origin(c.key); c.node.visible = false; add_child(c.node)
		c.steps = _make_steps(c)

func _make_steps(c: Cell) -> Array:
	var s := []
	for surface in c.data.collision: s.append([_build_collision.bind(c, surface), "collision " + surface])
	s.append([_collision_done.bind(c), "latency"])
	if not visuals: return s
	var order := {"g_road": 0, "g_park": 1, "g_walk": 2, "walls": 3, "roofs": 4}
	var ms: Array = c.data.meshes.duplicate(); ms.sort_custom(func(a, b): return order.get(a.name, 9) < order.get(b.name, 9))
	for m in ms: s.append([_build_mesh.bind(c, m), "mesh " + m.name])
	for k in c.data.props: s.append([_build_props.bind(c, k), "props " + k])
	return s

func _build(budget: float) -> void:
	var t0 := Time.get_ticks_usec(); var active: Array[Cell] = []
	for c: Cell in cells.values():
		if c.state == BUILDING: active.append(c)
	if active.is_empty(): stats.step_ms = 0.0; return
	# collision everywhere before visuals anywhere
	active.sort_custom(func(a: Cell, b: Cell) -> bool: return a.priority + (0.0 if not a.has_collision else 1e4) < b.priority + (0.0 if not b.has_collision else 1e4))
	for c in active:
		while not c.steps.is_empty():
			var st: Array = c.steps.pop_front(); var t := Time.get_ticks_usec()
			st[0].call()
			var ms := (Time.get_ticks_usec() - t) / 1000.0
			if ms > stats.worst_step_ms: stats.worst_step_ms = ms; stats.worst_step = st[1]
			if (Time.get_ticks_usec() - t0) / 1000.0 > budget: stats.step_ms = (Time.get_ticks_usec() - t0) / 1000.0; _finish(c); return
		_finish(c)
	stats.step_ms = (Time.get_ticks_usec() - t0) / 1000.0

func _finish(c: Cell) -> void:
	if not c.steps.is_empty(): return
	c.state = READY; c.node.visible = true; stats.loaded_total += 1
	if visuals: c.cover = _cover_sources(c.data.meshes)
	c.data.erase("meshes"); c.data.erase("collision")
	if c.far_node: c.far_node.visible = false
	cell_ready.emit(c.key)

static func _cover_sources(meshes: Array) -> Dictionary:
	var out := {"grass": [], "paved": []}
	for m in meshes:
		if m.name == "g_grass": out.grass.append([m.arrays[Mesh.ARRAY_VERTEX], m.arrays[Mesh.ARRAY_INDEX]])
		elif m.name in ["g_road", "g_walk", "g_drive", "g_park"]: out.paved.append([m.arrays[Mesh.ARRAY_VERTEX], m.arrays[Mesh.ARRAY_INDEX]])
	return out

func _build_collision(c: Cell, surface: String) -> void:
	var b := StaticBody3D.new(); b.collision_layer = 1; b.collision_mask = 0; b.set_meta(&"surface", StringName(surface))
	var s := ConcavePolygonShape3D.new(); s.backface_collision = false; s.set_faces(c.data.collision[surface])
	var pm := PhysicsMaterial.new(); pm.friction = 0.35 if surface == "solid" else 0.7; b.physics_material_override = pm
	var n := CollisionShape3D.new(); n.shape = s; b.add_child(n); c.node.add_child(b)

func _collision_done(c: Cell) -> void:
	c.has_collision = true
	var ms := float(Time.get_ticks_msec() - c.t_request)
	if _lat.size() < 64: _lat.append(ms)
	else: _lat[_lat_i % 64] = ms; _lat_i += 1
	var s := _lat.duplicate(); s.sort(); stats.p50_ms = s[s.size() / 2]; stats.p95_ms = s[mini(s.size() - 1, int(s.size() * 0.95))]

func _build_mesh(c: Cell, m: Dictionary) -> void:
	var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_LINES if m.lines else Mesh.PRIMITIVE_TRIANGLES, m.arrays)
	am.surface_set_material(0, Materials.world(m.name))
	var mi := MeshInstance3D.new(); mi.mesh = am; mi.name = m.name
	if m.name.begins_with("g_") or m.lines: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.node.add_child(mi)

func _build_props(c: Cell, kind: String) -> void: props.populate(c.node, kind, c.data.props[kind])

func _unload(c: Cell) -> void:
	if c.node: c.node.queue_free(); c.node = null
	c.data = {}; c.cover = {}; c.steps = []; c.has_collision = false; c.state = FAR; c.unwanted_since = 0; stats.unloaded_total += 1
	if c.far_node: c.far_node.visible = true
	cell_unloaded.emit(c.key)

## Blocks until every cell within `radius` is finished. For loading screens and tests only.
func load_now(radius := 200.0) -> void:
	var f := Vector2(focus.x, focus.z); var keep := max_jobs; var keep_r := view_radius; max_jobs = maxi(4, OS.get_processor_count()); view_radius = maxf(view_radius, radius)
	for i in 4000:
		plan(); _collect(); _build(1000.0)
		var left := 0
		for c: Cell in cells.values():
			if _rect_dist(c.rect, f) < radius and c.state != READY: left += 1
		if left == 0: break
		OS.delay_msec(1)
	max_jobs = keep; view_radius = keep_r; stats.worst_step_ms = 0.0; stats.worst_step = ""; stats.fallback_ticks = 0

func reset_measurements() -> void: _lat.clear(); _lat_i = 0; stats.p50_ms = 0.0; stats.p95_ms = 0.0; stats.worst_step_ms = 0.0; stats.worst_step = ""; stats.fallback_ticks = 0; stats.loaded_total = 0; stats.unloaded_total = 0

func _exit_tree() -> void:
	for c: Cell in cells.values():
		if c.task >= 0: WorkerThreadPool.wait_for_task_completion(c.task)

## Height of the drivable ground from the resident terrain grid.
func ground_height(x: float, z: float) -> float: return terrain.height(x, z)
