extends TestSuite
## Pure logic: formats, graph, camera maths, save file, garage, race line, settings.

func run() -> void:
	for id in VehicleSpec.CARS: check(VehicleSpec.validate(VehicleSpec.load_spec(id)).is_empty(), "spec valid: " + id)
	var bad := VehicleSpec.load_spec("halloran_vesper").duplicate(true); bad.drivetrain.gears = [2.0, 3.0]; check(VehicleSpec.validate(bad).size() > 0, "ascending gears are rejected")
	_camera(); _sticks(); _save(); _garage(); _cells(); _graph(); _races(); _settings()

func _camera() -> void:
	between(DriveCamera.vertical_fov(90, 16.0 / 9.0), 58.6, 58.8, "90 deg horizontal at 16:9 is vertical"); between(DriveCamera.vertical_fov(90, 1.0), 89.99, 90.01, "square aspect keeps fov")
	between(DriveCamera.vertical_fov(75, 16.0 / 9.0), 46.6, 46.8, "75 deg horizontal at 16:9 is vertical")

func _sticks() -> void:
	check(PlayerInput.shape(0.05, 0.08, 1.6) == 0.0, "stick dead zone"); check(is_equal_approx(PlayerInput.shape(1.0, 0.08, 1.6), 1.0), "full stick is full lock"); check(is_equal_approx(PlayerInput.shape(-1.0, 0.08, 1.6), -1.0), "symmetric")
	var last := -1.0; var ok := true
	for i in 101: var v := PlayerInput.shape(i / 100.0, 0.08, 1.6); ok = ok and v >= last; last = v
	check(ok, "stick response is monotonic")
	var unbound := []
	for a in Settings.ACTIONS: if not InputMap.has_action(a) or InputMap.action_get_events(a).is_empty(): unbound.append(a)
	check(unbound.is_empty(), "all %d actions are bound %s" % [Settings.ACTIONS.size(), unbound])
	var seen := {}; var dup := false
	for a in Settings.ACTIONS:
		for k in Settings.ACTIONS[a][0]: dup = dup or seen.has(k); seen[k] = a
	check(not dup, "no keyboard key is bound twice")

func _save() -> void:
	var p := "user://test_save.json"
	for q in [p, p + ".bak", p + ".tmp"]: if FileAccess.file_exists(q): DirAccess.remove_absolute(q)
	var s := SaveStore.new(); s.path = p; s.data.cash = 1234; s.car().look.paint = "ink"; check(s.save(), "save writes")
	var t := SaveStore.new(); t.path = p; check(t.load_file() and t.data.cash == 1234 and t.car().look.paint == "ink", "save round trip")
	check(t.record("r", 61.5, 1, 100) and t.data.cash == 1334 and t.data.wins.r == 1, "first result is a best"); check(not t.record("r", 70.0, 2, 0) and t.data.best.r == 61.5, "slower time does not replace best")
	var f := FileAccess.open(p, FileAccess.WRITE); f.store_string("{ broken"); f.close()
	var u := SaveStore.new(); u.path = p; check(u.load_file() and int(u.data.cash) == 1334, "damaged save falls back to the previous file")
	f = FileAccess.open(p, FileAccess.WRITE); f.store_string('{"version": 1, "cash": "lots", "look": 5}'); f.close(); var w := SaveStore.new(); w.path = p; check(w.load_file() and w.data.cash == 4000 and w.car().look is Dictionary, "wrong types are ignored")
	# a save from 0.4.x or older had one car; its paint, set-up and parts must stay with the Vesper
	f = FileAccess.open(p, FileAccess.WRITE); f.store_string('{"version": 1, "cash": 900, "look": {"paint": "moss", "wheel": "mesh8", "rim": "#17181a"}, "setup": {"ride": -0.5}, "upgrades": {"engine": 2}, "best": {"r": 50.0}}'); f.close()
	var o := SaveStore.new(); o.path = p; check(o.load_file() and o.data.car == "halloran_vesper" and o.car().look.paint == "moss" and int(o.car().upgrades.engine) == 2 and o.car().setup.ride == -0.5 and o.data.best.r == 50.0, "an old save keeps its car, parts and times")
	o.data.car = "v10_prototype"; check(o.car().upgrades.is_empty() and o.spec().id == "v10_prototype", "each car has its own parts"); o.car().look.paint = "ink"; o.save()
	var o2 := SaveStore.new(); o2.path = p; check(o2.load_file() and o2.data.car == "v10_prototype" and o2.car().look.paint == "ink" and o2.car("halloran_vesper").look.paint == "moss", "chosen car and both garages survive a save")
	for q in [p, p + ".bak", p + ".tmp"]: if FileAccess.file_exists(q): DirAccess.remove_absolute(q)

func _garage() -> void:
	var base := VehicleSpec.load_spec("halloran_vesper"); var s := {"cash": 4000, "upgrades": {}, "setup": {}}; var hp0: int = Garage.peak(Garage.build(base, s)).hp
	check(JSON.stringify(Garage.build(base, s)) == JSON.stringify(base), "stock set-up equals the base spec"); between(hp0, 210, 240, "stock power, hp")
	check(not Garage.buy({"cash": 10}, {"upgrades": {}}, "engine"), "cannot buy without cash")
	s.cash = 100000
	for part in Garage.PARTS:
		for i in Garage.PARTS[part].levels.size(): check(Garage.buy(s, s, part), "buy %s level %d" % [part, i + 1])
		if Garage.buy(s, s, part): check(false, "bought past the last level of " + part)
	var b := Garage.build(base, s); check(VehicleSpec.validate(b).is_empty(), "fully upgraded spec is valid"); between(Garage.peak(b).hp, 300, 420, "upgraded power, hp"); check(b.mass_kg < base.mass_kg and b.tires.front.mu > base.tires.front.mu, "weight and tire parts take effect")
	check(base.mass_kg == VehicleSpec.load_spec("halloran_vesper").mass_kg, "building does not modify the base spec")

func _cells() -> void:
	check(CellFile.parse("res://data/world/none.cell").has("error"), "missing cell reports an error")
	var p := "user://bad.cell"; var f := FileAccess.open(p, FileAccess.WRITE); f.store_string("AHC1____junk"); f.close(); check(CellFile.parse(p).has("error"), "damaged cell reports an error"); DirAccess.remove_absolute(p)
	for area in Session.AREAS:
		var m := VehicleSpec.read_json("res://data/world/%s/manifest.json" % area); var bad := 0; var big := 0; var empty := 0
		for k in m.cells:
			var d := CellFile.parse("res://data/world/%s/c_%s.cell" % [area, k])
			if d.has("error"): bad += 1; continue
			big = maxi(big, d.tris); if d.collision.is_empty(): empty += 1
			for q in d.meshes:
				var a: Array = q.arrays; var n: int = a[Mesh.ARRAY_VERTEX].size()
				for i in a[Mesh.ARRAY_INDEX]: if i < 0 or i >= n: bad += 1; break
				for v in [Vector3.INF, Vector3(NAN, 0, 0)]: if a[Mesh.ARRAY_VERTEX].has(v): bad += 1
		check(bad == 0 and empty == 0, "%s: all %d cells parse, indices in range, all have collision (largest %d tris)" % [area, m.cells.size(), big])
	var r := VehicleSpec.read_json("res://data/world/valley_stream/report.json"); var hp: Dictionary = r.height_provenance; var measured := int(hp.get("lidar", 0) + hp.get("lidar_approximate", 0))
	check(measured > 0.9 * r.buildings, "%d of %d Valley Stream buildings have a height fitted to the aerial survey" % [measured, int(r.buildings)])
	var c := CellFile.parse("res://data/world/valley_stream/c_-4_-5.cell"); var top := -INF  # the tall flat-roofed block at the corner where free roam starts: 8.9 m in the survey
	for q in c.meshes: if q.name == "roofs": for v in q.arrays[Mesh.ARRAY_VERTEX]: if v.x < 34.0 and v.z < 38.0 and v.x > 18.0 and v.z > 14.0: top = maxf(top, v.y)
	var gy := INF
	for q in c.meshes: if q.name == "g_road": for v in q.arrays[Mesh.ARRAY_VERTEX]: if v.x < 40.0 and v.z < 45.0: gy = minf(gy, v.y)
	between(top - gy, 8.2, 9.8, "corner block at the spawn stands as tall as the survey says, m")

func _graph() -> void:
	var g := RoadGraph.load_area("valley_stream"); var h := g.nearest(Vector2(-486, -538)); check(h and h.edge.street == "North Central Avenue", "nearest road at the spawn is North Central Avenue")
	check(g.nearest(Vector2(9999, 9999)).is_empty(), "off the map gives no road")
	# brute force comparison for the binned search
	var r := RandomNumberGenerator.new(); r.seed = 4; var worst := 0.0
	for i in 60:
		var p := Vector2(r.randf_range(-700, 700), r.randf_range(-750, 750)); var best := 1e9
		for e in g.edges:
			for k in e.pts.size() - 1: best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, e.pts[k], e.pts[k + 1])))
		var q := g.nearest(p, 120.0); if best < 119.0: worst = maxf(worst, absf(q.dist - best) if q else 1e9)
	between(worst, 0, 0.001, "binned nearest-road search against brute force, m")
	var reach := g.reachable(h.point, -h.dir, 300.0); var far := 0.0; var dirs := {}
	for q in reach: far = maxf(far, q[1]); dirs[Vector2i((q[0] - h.point) / 90.0)] = true
	check(far <= 300.0 and dirs.size() > 5, "look-ahead covers several branches (%d zones)" % dirs.size())
	var rt := g.route([Vector2(-520, -640), Vector2(420, 190)]); check(rt.pts.size() > 10 and "West Merrick Road" in rt.streets, "route runs along West Merrick Road")
	var gap := 0.0; for i in rt.pts.size() - 1: gap = maxf(gap, rt.pts[i].distance_to(rt.pts[i + 1]))
	check(gap < 250.0, "route is continuous")

func _races() -> void:
	for d in Session.races():
		var g := RoadGraph.load_area(d.area); var way := []; for w in d.route: way.append(Vector2(w[0], w[1]))
		var r := g.route(way, d.type == "circuit"); var l := RaceLine.build(r, d.type == "circuit"); var off := 0.0; var slow := INF; var fast := 0.0
		for i in l.pts.size(): off = maxf(off, g.nearest(l.pts[i], 60.0).dist); slow = minf(slow, l.speed[i]); fast = maxf(fast, l.speed[i])
		var m := VehicleSpec.read_json("res://data/world/%s/manifest.json" % d.area); var box := Barriers.playable(m); var inside := true; for p in l.pts: inside = inside and box.grow(-6.0).has_point(p)
		var spur := false
		for i in r.nodes.size() - 2: spur = spur or r.nodes[i] == r.nodes[i + 2]
		check(not spur, "%s: no out-and-back spur" % d.name)
		check(l.length > 800.0 and off < 7.0 and inside, "%s: %.0f m, stays on the road (%.1f m off centre at most) and in bounds" % [d.name, l.length, off]); check(slow > 4.0 and fast > 30.0, "%s: target speed %.0f to %.0f km/h  via %s" % [d.name, slow * 3.6, fast * 3.6, ", ".join(r.streets)])

func _settings() -> void:
	var p := "user://test_settings.json"; var f := FileAccess.open(p, FileAccess.WRITE); f.store_string('{"units": "kmh", "quality": 9, "fov": "wide", "nonsense": 1}'); f.close()
	var u: String = Settings.get_value("units"); Settings.load_file(p); check(Settings.get_value("units") == "kmh" and Settings.get_value("quality") == 2 and Settings.get_value("fov") == 75.0, "settings file is sanitised")
	check(Settings.speed_text(27.7778) == 100, "100 km/h reads 100"); Settings.set_value("units", "mph"); check(Settings.speed_text(26.8224) == 60, "60 mph reads 60"); Settings.set_value("units", u); Settings.set_value("quality", 1); DirAccess.remove_absolute(p)
