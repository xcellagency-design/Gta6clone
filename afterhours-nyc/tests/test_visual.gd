extends TestSuite
## Structure behind the look, checked without a GPU: textures, shaders and their uniforms, prop
## meshes, dressing rows, ground cover and the effect nodes. How it looks is judged from screenshots.

func run() -> void:
	_textures(); _shaders(); _props(); _help(); _crowd(); await _garage(); await _cover(); await _fx()

## Every car can be picked in the garage and has its model, wheels, sound, dial and camera points.
func _garage() -> void:
	var old := Session.store; Session.store = SaveStore.new(); Session.store.path = "user://test_garage.json"; Session.store.data = SaveStore.fresh()
	var m: Node = load("res://game/ui/main_menu.tscn").instantiate(); add_child(m); m.garage(); await ticks(2)
	check(m.car.spec.id == "halloran_vesper", "the garage opens with the Vesper")
	for i in [1, 0]:
		var id: String = VehicleSpec.CARS[i]; var pick: OptionButton = m.page.find_children("*", "OptionButton", true, false)[0]; pick.select(i); pick.item_selected.emit(i); await ticks(3)
		var s: Dictionary = m.car.spec; var lost := []
		for w in VehicleVisual.styles(s): if not ResourceLoader.exists("res://assets/vehicles/wheel_%s.glb" % w): lost.append(w)
		var snd: String = s.engine.get("sound", "")
		for r in VehicleAudio.SETS[snd]: for on in ["on", "off"]: var f := "res://assets/audio/engine_%s%s_%d.wav" % [snd + "_" if snd else "", on, r]; if not ResourceLoader.exists(f): lost.append(f)
		if Materials.tex(s.get("gauge", {}).get("map", "pbr/gauge")) == null: lost.append("gauge")
		check(s.id == id and Session.store.data.car == id and m.visual.is_inside_tree() and lost.is_empty(), "%s can be picked and is complete %s" % [s.name, lost])
	m.queue_free(); await ticks(2); Session.store = old
	for q in ["user://test_garage.json", "user://test_garage.json.bak"]: if FileAccess.file_exists(q): DirAccess.remove_absolute(q)

## Every key the game listens to is in the controls list.
func _help() -> void:
	var text := " ".join(PauseMenu.HELP.map(func(r): return r[1])); var words := text.replace(",", " ").split(" ", false); var missing := []
	var named := {"Escape": "Esc", "Up": "arrows", "Down": "arrows", "Left": "arrows", "Right": "arrows"}
	for a in Settings.ACTIONS:
		for k in Settings.ACTIONS[a][0]: var n := OS.get_keycode_string(k); if not named.get(n, n) in words: missing.append("%s (%s)" % [a, n])
	check(missing.is_empty(), "every key is in the controls list, missing %s" % [missing])
	var pad := PauseMenu.controls_table(); check(pad.get_child_count() == 3 * (PauseMenu.HELP.size() + 1), "controls table has %d rows" % PauseMenu.HELP.size()); pad.free()

## Traffic and pedestrian meshes: size, materials that react to brake lights and wheel roll, body data.
func _crowd() -> void:
	for i in PropLibrary.CARS.size():
		var m := PropLibrary.shared().mesh(PropLibrary.CARS[i]); var d: Array = Traffic.TYPES[i]; var b := m.get_aabb().size; var live := 0
		for s in m.get_surface_count(): if TrafficView._material(m.surface_get_material(s), i, d): live += 1
		check(absf(b.z - d[0]) < 0.15 and absf(b.y - d[2]) < 0.15 and live == 5, "%s is %.2f x %.2f m, %d live materials" % [PropLibrary.CARS[i], b.z, b.y, live])
	for i in Pedestrians.MODELS:
		var tri := []; var ok := true
		for tail in ["", "_far"]:
			var s: Node = load("res://assets/people/person%d%s.glb" % [i, tail]).instantiate(); var m: Mesh = s.find_children("*", "MeshInstance3D", true, false)[0].mesh; var a := m.surface_get_arrays(0); var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]; tri.append(a[Mesh.ARRAY_INDEX].size() / 3)
			for q in uv: if absf(q.x - roundf(q.x)) > 0.01 or absf(q.y - roundf(q.y)) > 0.01 or q.x > 9.01 or q.y > 7.01 or q.y < -0.01: ok = false
			s.free()
		check(ok and tri[1] < tri[0] * 0.3, "person%d: %d triangles, %d far away, clean limb data" % [i, tri[0], tri[1]])

func _textures() -> void:
	var sizes := []; var ok := true
	for n in ["albedo", "normal", "orh"]:
		var t = load("res://assets/textures/pbr/%s.jpg" % n); ok = ok and t is TextureLayered and t.get_layers() == Materials.LAYERS.size() and t.has_mipmaps(); sizes.append(t.get_width() if t else 0)
	check(ok, "PBR arrays hold %d layers with mipmaps, %s px" % [Materials.LAYERS.size(), sizes])
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/textures/pbr/layers.json")); check(Materials.LAYERS.all(func(n): return d.has(n) and d[n].mean.size() == 3), "every layer has a mean colour")
	var used := {}; var missing := []; var call := RegEx.create_from_string("\\btex\\(\"([^\"]+)\"\\)")
	for f in _scripts("res://game"): for m in call.search_all(FileAccess.get_file_as_string(f)): used[m.get_string(1)] = true
	for n in used: if not ResourceLoader.exists("res://assets/textures/%s.png" % n): missing.append(n)
	check(used.size() >= 8 and missing.is_empty(), "%d textures named in scripts exist, missing %s" % [used.size(), missing])

static func _scripts(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir): if f.ends_with(".gd"): out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir): out.append_array(_scripts(dir + "/" + d))
	return out

## A parameter that no longer exists in its shader is silently ignored by the engine, so look for it.
func _shaders() -> void:
	var n := 0; var bad := []
	for f in DirAccess.get_files_at("res://game/shaders"):
		if not f.trim_suffix(".remap").ends_with(".gdshader"): continue
		var s: Shader = load("res://game/shaders/" + f.trim_suffix(".remap")); n += 1
		if s == null or s.code.is_empty(): bad.append(f)
	check(n >= 20 and bad.is_empty(), "%d shaders load %s" % [n, bad])
	for k in ["wetness", "night", "clock_s", "rain", "detail", "wake"]: check(ProjectSettings.has_setting("shader_globals/" + k), "global uniform " + k)
	var names := []; var regex := RegEx.create_from_string("(?m)^\\s*\"(\\w+)\"(?:, \"(\\w+)\")*: ?return"); var loose := []
	for m in regex.search_all(FileAccess.get_file_as_string("res://game/world/materials.gd")): names.append(m.get_string(1))
	for k in names:
		var mat := Materials.world(k); if mat is not ShaderMaterial: continue
		var code: String = mat.shader.code + FileAccess.get_file_as_string("res://game/shaders/pbr.gdshaderinc") + FileAccess.get_file_as_string("res://game/shaders/ground_common.gdshaderinc")
		for p in _params(mat): if not RegEx.create_from_string("uniform[^;]*\\b%s\\b" % p).search(code): loose.append(k + "." + p)
	check(names.size() > 25 and loose.is_empty(), "%d materials set only parameters their shader has %s" % [names.size(), loose])

static func _params(m: ShaderMaterial) -> Array:
	var out := []
	for p in m.get_property_list(): if p.name.begins_with("shader_parameter/") and m.get(p.name) != null: out.append(p.name.get_slice("/", 1))
	return out

func _props() -> void:
	var lib := PropLibrary.shared(); lib.preload_all(); var tris := 0; var empty := []
	for id in lib._mesh:
		var m: ArrayMesh = lib._mesh[id]; var n := 0
		for i in m.get_surface_count(): n += m.surface_get_array_index_len(i) / 3
		tris += n; if n == 0 or m.get_aabb().size.length() < 0.05: empty.append(id)
	check(lib._mesh.size() == PropLibrary.RANGE.size() + 3 + 3 + PropLibrary.PAIRED.size() and empty.is_empty(), "%d prop meshes, %d triangles %s" % [lib._mesh.size(), tris, empty])
	for id in PropLibrary.CARS: var a := lib.mesh(id).get_aabb(); check(a.size.z > 3.6 and a.size.z < 6.2 and a.size.x > 1.6 and a.size.x < 2.4 and absf(a.position.y) < 0.12, "%s is car sized and stands on the ground: %s" % [id, a.size.snapped(Vector3.ONE * 0.01)])

func _cover() -> void:
	var w := WorldStreamer.new(); add_child(w); w.setup("valley_stream", true); w.set_focus(Vector3.ZERO, Vector3.ZERO); w.load_now(200.0); await ticks(2); var kinds := {}; var cell: WorldStreamer.Cell = null; var hang := 0; var n := 0
	for c: WorldStreamer.Cell in w.cells.values():
		if c.state != WorldStreamer.READY: continue
		for k in c.data.props: kinds[k] = kinds.get(k, 0) + c.data.props[k].size() / 6
		if cell == null and not c.cover.is_empty() and not c.cover.grass.is_empty(): cell = c
		for k in ["stoop", "cond", "bin", "fence", "shrub", "manhole", "drain"]:
			var r: PackedFloat32Array = c.data.props.get(k, PackedFloat32Array())
			for i in range(0, r.size(), 6): n += 1; hang += int(absf(r[i + 1] - w.ground_height(c.key.x * w.cell_size + r[i], c.key.y * w.cell_size + r[i + 2])) > 0.45)
	for k in ["stoop", "porch", "chimney", "gutter", "pipe", "fence", "awning", "hvac", "manhole", "shrub", "cornice", "coping", "porch_deep"]: check(kinds.get(k, 0) > 0, "%s near the centre: %d" % [k, kinds.get(k, 0)])
	# parts fixed to a wall must be on its outer side: a ray from outside, back through the part, meets the wall
	var space := w.get_world_3d().direct_space_state; var on := 0; var off := 0
	for c: WorldStreamer.Cell in w.cells.values():
		if c.state != WorldStreamer.READY or not c.has_collision: continue
		for k in ["awning", "coping", "cornice", "pipe", "porch", "porch_deep", "canopy", "meter"]:
			var r: PackedFloat32Array = c.data.props.get(k, PackedFloat32Array())
			for i in range(0, r.size(), 6):
				var o := Vector3(c.key.x * w.cell_size + r[i], r[i + 1] + (1.0 if k in ["pipe", "porch", "porch_deep"] else 0.05), c.key.y * w.cell_size + r[i + 2]); var out_ := Vector3(sin(r[i + 3]), 0, cos(r[i + 3]))
				if space.intersect_ray(PhysicsRayQueryParameters3D.create(o + out_ * 0.25, o - out_ * 0.2)).is_empty(): off += 1
				else: on += 1
	check(on > 300 and off <= on / 50, "wall parts are on the outside of their wall (%d are, %d are not)" % [on, off])
	check(n > 100 and hang <= n / 100, "ground props stand on the ground (%d of %d off by more than 0.45 m)" % [hang, n])
	if not check(cell != null, "cells keep their grass triangles"): return
	var t0 := Time.get_ticks_usec(); var a := GroundCover.scatter(cell.key, cell.cover, 0); var ms := (Time.get_ticks_usec() - t0) / 1000.0; var b := GroundCover.scatter(cell.key, cell.cover, 0); var count := 0; var same := a.size() == b.size(); var up := true
	for i in a.size(): same = same and a[i][3] == b[i][3]; count += a[i][3].size() / 12; up = up and a[i][3][5] > 0.0
	check(same and up and count > 500, "ground cover is repeatable: %d instances in %d tiles, %.0f ms on a worker" % [count, a.size(), ms])
	var g := GroundCover.new(); add_child(g); Settings.set_value("quality", 1); g.setup(w)
	var until := Time.get_ticks_msec() + 4000   # worker threads run in real time
	while Time.get_ticks_msec() < until and g._cells.values().filter(func(v): return v != null).size() < 2: g.update(Vector3.ZERO, 0.21); await get_tree().process_frame
	for i in 60: g.update(Vector3.ZERO, 0.0); await get_tree().process_frame
	check(g.instances > 1000, "%d cover instances placed around the camera" % g.instances)
	for c: WorldStreamer.Cell in w.cells.values(): if c.state == WorldStreamer.READY: w._unload(c)
	check(g.instances == 0 and g._cells.values().all(func(v): return v == null), "unloading cells removes their cover (%d left)" % g.instances)
	g.queue_free(); w.queue_free(); await ticks(2)

func _fx() -> void:
	Settings.set_value("quality", 1); var spec := VehicleSpec.load_spec("halloran_vesper"); var floor_ := StaticBody3D.new(); var cs := CollisionShape3D.new(); cs.shape = WorldBoundaryShape3D.new(); floor_.add_child(cs); add_child(floor_)
	var car := VehicleController.new(); car.configure(spec, VehicleSpec.load_preset("street")); add_child(car); car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 0))); var f := VehicleFx.new(); car.add_child(f); f.setup(car); await ticks(60)
	var tex := []
	for g in f.find_children("*", "GPUParticles3D", true, false): if g.draw_pass_1 == null or g.process_material == null or g.draw_pass_1.surface_get_material(0) == null: tex.append(g.name)
	check(tex.is_empty() and f._streaks.size() == 2 and f._tracks.size() == 2, "particle systems and trail ribbons are complete %s" % [tex])
	car.wetness = 1.0; car.throttle = 1.0; await ticks(600); check(car.speed > 12.0, "test car is moving, %.0f m/s" % car.speed); check(f._spray.all(func(g): return g.emitting) and f._drops.emitting and not f._smoke[0].emitting, "wet road: spray and droplets, no smoke")
	f.night = 1.0; await ticks(2); check(f._streaks[0].emitting and float(f._streak_mat.get_shader_parameter("strength")) > 0.0, "tail lamps draw trails at night"); f.night = 0.0; await ticks(2); check(not f._streaks[0].emitting, "and not by day")
	car.wetness = 0.0; car.throttle = 0.0; car.handbrake = 1.0; car.steer = 0.8; var smoked := false
	for i in 120: await ticks(1); smoked = smoked or f._smoke[0].emitting or f._smoke[1].emitting
	check(smoked and f._next > 4 and not f._spray[0].emitting, "dry slide: tyre smoke and %d marks" % f._next)
	Events.vehicle_impact.emit(car, 5.0); check(f._burst.emitting, "an impact throws sparks"); car.queue_free(); floor_.queue_free(); await ticks(2)
