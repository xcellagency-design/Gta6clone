extends TestSuite
## The streamed world. Parts run as separate processes:
##   cover <area>   every road is solid, matches the terrain grid and is clear of obstacles
##   stream <m/s> [data dir]  real-time run along the longest race line, writes a CSV row set

func run() -> void:
	match args[0] if args.size() else "cover":
		"cover": await _cover(args[1] if args.size() > 1 else "valley_stream")
		"stream": await _stream(float(args[1]) if args.size() > 1 else 67.0, args[2] if args.size() > 2 else "")

func _cover(area: String) -> void:
	var w := WorldStreamer.new(); add_child(w); check(w.setup(area, false), area + " loads"); w.set_physics_process(false)
	var bar := Barriers.new(); add_child(bar); bar.setup(w, false)
	w.load_now(9000.0); var ready := 0
	for c in w.cells.values(): if c.state == WorldStreamer.READY: ready += 1
	check(ready == w.cells.size(), "all %d cells load" % w.cells.size())
	w.set_process(false); await ticks(3)
	var space := get_world_3d().direct_space_state; var box := Barriers.playable(w.manifest).grow(-6.0); var n := 0; var miss := 0; var gaps := 0; var thin := {}; var gap_at := []; var worst := 0.0; var worst_at := Vector2.ZERO; var steep := []; var blocked := {}; var spots := []
	var q := PhysicsShapeQueryParameters3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(1.8, 0.9, 3.0); q.shape = bs; q.collision_mask = 1
	for e in w.graph.edges:
		for i in e.pts.size() - 1:
			var a: Vector2 = e.pts[i]; var b: Vector2 = e.pts[i + 1]; var steps := maxi(1, int(a.distance_to(b) / 6.0))
			for k in steps:
				var p := a.lerp(b, float(k) / steps)
				if not box.has_point(p): continue
				n += 1; var gy := w.ground_height(p.x, p.y)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, gy + 3.0, p.y), Vector3(p.x, gy - 8.0, p.y), 1))
				if hit.is_empty(): miss += 1; continue
				if w.terrain.is_ancestor_of(hit.collider): gaps += 1; thin[e.street + "/" + e.kind] = thin.get(e.street + "/" + e.kind, 0) + 1; if thin.size() < 9: gap_at.append(p.round())  # the coarse fallback showed through
				var err := absf(hit.position.y - gy)
				if err > worst: worst = err; worst_at = p
				if hit.normal.y < 0.9: steep.append("%s %s/%s" % [p.snappedf(0.1), e.street, e.kind])
				var d := (b - a).normalized(); q.transform = Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)), Vector3(p.x, hit.position.y + 0.85, p.y))
				for h in space.intersect_shape(q, 2): blocked[e.street + "/" + e.kind] = blocked.get(e.street + "/" + e.kind, 0) + 1; spots.append("%s %s" % [p.round(), h.collider.get_meta(&"surface", h.collider.name)]); break
	check(n > 500, "%d road points tested" % n); check(miss == 0, "no holes in the road (%d misses)" % miss)
	var alley := func(k: String) -> bool: return k.ends_with("/service") or k.ends_with("/unknown")
	check(thin.keys().all(alley), "every street stands on its own collision, not the coarse fallback"); check(blocked.keys().all(alley), "street centre lines are clear of solid objects %s" % [blocked])
	# known issue: a few unnamed service alleys run through mapped buildings or unpaved lots
	check(gaps <= 21 and spots.size() <= 7, "alleys: %d of %d points on fallback ground, %d blocked %s" % [gaps, n, spots.size(), spots]); check(steep.is_empty(), "no near-vertical road faces %s" % [steep])
	between(worst, 0.0, 0.35, "largest road / terrain-grid mismatch, m, at %s" % worst_at.round())

## Moves the streaming focus along a real route at constant speed in real time, building meshes as
## the game does. The headless renderer accepts meshes without a GPU upload, so upload time is not in
## these figures.
func _stream(v: float, dir: String) -> void:
	Engine.max_fps = 60
	var def: Dictionary = Session.races().filter(func(d): return d.id == "sunrise_loop")[0]
	var w := WorldStreamer.new(); add_child(w); check(w.setup(def.area, true, dir), "area loads"); w.props.preload_all()
	var way := []; for q in def.route: way.append(Vector2(q[0], q[1]))
	var line := RaceLine.build(w.graph.route(way, true), true); var n := line.pts.size(); var s := 0.0
	w.set_focus(Vector3(line.pts[0].x, 0, line.pts[0].y), Vector3.ZERO); w.load_now(150.0); w.reset_measurements()
	var t0 := Time.get_ticks_usec(); var last := t0; var dts: Array[float] = []; var low := INF; var short := 0; var peak := 0; var work: Array[float] = []; var rows := PackedStringArray(["t_s,x,z,loaded,queued,required_m,nearest_missing_m,step_ms,p95_ms,mbytes"]); var next := 0.0
	while Time.get_ticks_usec() - t0 < 32_000_000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec(); var dt := (now - last) / 1e6; last = now; dts.append(dt * 1000.0)
		s += v * dt; var i := int(s / RaceLine.STEP) % n; var d := line.dir(i); var p := line.pts[i]
		w.set_focus(Vector3(p.x, 0, p.y), Vector3(d.x, 0, d.y) * v)
		var st := w.stats; work.append(st.step_ms); peak = maxi(peak, st.bytes)
		if st.nearest_missing_m > 0.0: low = minf(low, st.nearest_missing_m)
		if st.nearest_missing_m > 0.0 and st.nearest_missing_m < v * 0.5: short += 1
		var t := (now - t0) / 1e6
		if t >= next: next += 0.25; rows.append("%.2f,%.0f,%.0f,%d,%d,%.0f,%.0f,%.2f,%.0f,%.1f" % [t, p.x, p.y, st.loaded, st.queued, st.required_m, st.nearest_missing_m, st.step_ms, st.p95_ms, st.bytes / 1048576.0])
	dts.sort(); work.sort(); var st := w.stats
	var tag := "cell%d_v%d" % [int(w.cell_size), int(v)]; var out := OS.get_environment("BENCH_OUT")
	if out: var f := FileAccess.open(out.path_join("stream_%s.csv" % tag), FileAccess.WRITE); if f: f.store_string("\n".join(rows) + "\n")
	print("  STREAM %s: loads %d unloads %d latency p50 %.0f p95 %.0f ms; build step p95 %.2f p99 %.2f ms, worst single step %.2f ms (%s); frame p95 %.1f p99 %.1f max %.1f ms; nearest unloaded cell %.0f m; peak %.1f MB" % [tag, st.loaded_total, st.unloaded_total, st.p50_ms, st.p95_ms, work[int(work.size() * 0.95)], work[int(work.size() * 0.99)], st.worst_step_ms, st.worst_step, dts[int(dts.size() * 0.95)], dts[int(dts.size() * 0.99)], dts[-1], low, peak / 1048576.0])
	check(st.loaded_total > 20 and st.unloaded_total > 5, "cells stream in and out"); check(st.fallback_ticks == 0, "collision always resident under the car (%d fallback ticks)" % st.fallback_ticks)
	check(short == 0, "collision always ready at least half a second ahead (%d frames short, closest %.0f m)" % [short, low])
