extends TestSuite
## Traffic and pedestrians in the real neighbourhood, headless.
##   traffic flow [seconds]   everyday traffic, watched for overlaps, red lights and gridlock
##   traffic crash            driving into a traffic car
##   traffic people           walking, crossing, dodging and being knocked over

var d: Drive

func run() -> void:
	Session.area = "valley_stream"; Session.activity = "free"; Session.weather = "after_rain"; Settings.set_value("traffic", 0); Settings.set_value("pedestrians", 0)
	match args[0] if args.size() else "flow":
		"flow": await _flow(int(args[1]) if args.size() > 1 else 150)
		"crash": await _crash()
		"people": await _people()

func _open_drive() -> void: d = load(Session.SCENE).instantiate(); add_child(d); await ticks(30)

func _put(street: String, near: Vector2, side := 1.0) -> Dictionary:
	var h := d.streamer.graph.find_street(street, near); var q: Vector2 = h.dir; var p: Vector2 = h.point + Vector2(-q.y, q.x) * h.edge.width * 0.5 * side
	d.player.place(Transform3D(Basis(Vector3.UP, atan2(q.x, q.y)), Vector3(p.x, d.streamer.ground_height(p.x, p.y) + 0.1, p.y))); d.streamer.set_focus(d.player.global_position, Vector3.ZERO); d.streamer.load_now(260.0); return h

static func _corners(c: Traffic.Car) -> PackedVector2Array:
	var z := Vector2(c.xf.basis.z.x, c.xf.basis.z.z).normalized(); var x := Vector2(-z.y, z.x); var p := c.middle(); var l: float = Traffic.TYPES[c.type][0] * 0.5 - 0.05; var w: float = Traffic.TYPES[c.type][1] * 0.5 - 0.05
	return PackedVector2Array([p + z * l + x * w, p + z * l - x * w, p - z * l - x * w, p - z * l + x * w])

func _flow(seconds: int) -> void:
	await _open_drive(); _put("Rockaway Avenue", Vector2(300, 500), 1.25); d.player.freeze = true  # parked on the pavement, out of the way
	var t := d.traffic; var trace := OS.has_environment("TRACE"); t.set_level(3); t.populate(20.0)
	check(t.net.usable.size() > 600, "%d drivable ways" % t.net.usable.size()); check(t.cars.size() == Traffic.COUNT[3], "%d cars on the streets" % t.cars.size())
	if trace: t.stuck.connect(func(c: Traffic.Car) -> void: print("  trace stuck t=%.0f car %d on %s %s ctl %d d %.1f go %s turn %s blocker %s inside node %s, light %d" % [t.clock, c.id, c.leg.edge.street, c.leg.edge.kind, c.leg.control, c.leg.length - c.s, c.go, c.next.turn if c.next else "none", ("car %d v %.1f" % [c.blocker.id, c.blocker.v]) if c.blocker is Traffic.Car else str(c.blocker), t._inside.get(c.leg.node, []).map(func(o): return "%d wait %.0f" % [o.id, o.wait]), LaneNet.signal_state(c.leg.node, c.leg.group, t.clock)]))
	var red := 0; var overlap := {}; var moving := 0.0; var n := 0; var far := 0.0; var lane_err := 0.0; var ran := {}; var last := {}; var crossed := 0; var jump := 0.0; var turns := {-1: 0, 0: 0, 1: 0}; var low := 0; var where := {}
	for k in seconds * 30:
		await ticks(4)
		for c in t.cars:
			var l: Array = last.get(c.id, [])
			if l and l[0] != c.leg:
				crossed += 1; turns[c.leg.turn] += 1
				if l[0].control == LaneNet.SIGNAL and t.net.ways[l[0].node] >= 3 and LaneNet.signal_state(l[0].node, l[0].group, t.clock) == 0: red += 1; if trace: print("  trace red: car %d v %.1f" % [c.id, c.v])
				if l[0].control == LaneNet.STOP and not l[2]: ran[c.id] = true
			if l: jump = maxf(jump, (c.middle() - l[1]).length() - maxf(c.v, l[3]) * 4.0 / 120.0)
			last[c.id] = [c.leg, c.middle(), (l[2] if l and l[0] == c.leg else false) or c.v < 0.4, c.v]
		if k % 5: continue
		for i in t.cars.size():
			var a := t.cars[i]; moving += a.v; n += 1
			if a.v < 0.3: low += 1
			var h := d.streamer.graph.nearest(a.front, 20.0); if h: lane_err = maxf(lane_err, h.dist - h.edge.width * 0.5)
			for j in range(i + 1, t.cars.size()):
				var b := t.cars[j]
				if a.middle().distance_squared_to(b.middle()) > 40.0: continue
				if not Geometry2D.intersect_polygons(_corners(a), _corners(b)).is_empty():
					if trace and not overlap.has(Vector2i(a.id, b.id)): print("  trace overlap t=%.0f cars %d,%d v %.1f %.1f %s->%s | %s->%s ctl %d %d inside %d %d turn %d %d at %s" % [k / 30.0, a.id, b.id, a.v, b.v, a.leg.edge.street, a.leg.lane, b.leg.edge.street, b.leg.lane, a.leg.control, b.leg.control, a.inside, b.inside, a.leg.turn, b.leg.turn, a.middle().round()])
					overlap[Vector2i(a.id, b.id)] = true
	print("  STREAM traffic: %d s, mean %.1f m/s, standing %.0f%%, %d junctions passed (left %d, straight %d, right %d), %s" % [seconds, moving / n, 100.0 * low / n, crossed, turns[-1], turns[0], turns[1], t.stats])
	check(overlap.is_empty(), "no two cars overlap (%d pairs)" % overlap.size()); check(red == 0, "nobody enters on red (%d)" % red); check(ran.is_empty(), "everybody stops at stop signs (%d ran one)" % ran.size())
	check(moving / n > 3.0, "traffic flows, mean %.1f m/s" % (moving / n)); check(crossed > seconds * 0.8, "%d junctions passed" % crossed); check(turns[-1] > 3 and turns[1] > 3, "cars turn both ways")
	check(lane_err < 1.0, "cars stay on the road (%.2f m past the edge)" % lane_err); check(jump < 0.15, "no jumps (%.2f m)" % jump); check(t.stats.stuck <= 2, "no gridlock (%d cars removed after 45 s)" % t.stats.stuck)
	check(t.cars.size() >= Traffic.COUNT[3] - 4, "population holds at %d" % t.cars.size())
	print("  STREAM traffic cost: %.2f ms per tick for %d cars" % [t.stats.us / 1000.0, t.cars.size()]); check(t.stats.us < 1500.0, "traffic takes %.2f ms of an 8.3 ms tick" % (t.stats.us / 1000.0))
	t.set_level(1); check(t.cars.size() <= Traffic.COUNT[1], "light traffic thins out"); t.set_level(0); check(t.cars.is_empty(), "traffic off empties the streets")

func _crash() -> void:
	await _open_drive(); var t := d.traffic; var h := _put("North Grove Street", Vector2(0, 0), 0.0); var e: RoadGraph.Edge = h.edge; var q: Vector2 = h.dir; var f := Vector3(q.x, 0, q.y); var p := d.player; d.input.enabled = false; d.input.car = null
	# a car comes up behind the player standing in its lane: it must stop, wait, sound the horn, then go round
	var honks := []; t.honk.connect(func(c): honks.append(c.id)); var lane := Vector2(-q.y, q.x) * 1.3; var at: Vector2 = h.point + lane; p.place(Transform3D(Basis(Vector3.UP, atan2(q.x, q.y)), Vector3(at.x, p.global_position.y, at.y))); p.brake = 1.0
	var c := t.add_car(e, true, 0, 9.0, h.s - 34.0); t.level = 1; t._spawn_t = 1e9; var closest := INF; var passed_by := false; var hits := [0]; t.crashed.connect(func(_c, _v): hits[0] += 1)
	for i in 120 * 25:
		await ticks(1); p.brake = 0.0 if absf(p.speed) < 0.05 else 1.0; var gap := (Vector2(p.global_position.x, p.global_position.z) - c.middle()).dot(q)
		if gap > 0.0 and absf(c.side) < 0.3: closest = minf(closest, gap - 4.6)
		if gap < -8.0: passed_by = true; break
	check(closest > 0.6 and closest < 6.5, "traffic stops %.1f m behind a car standing in its lane" % closest); check(not honks.is_empty(), "and sounds its horn"); check(passed_by and hits[0] == 0, "then drives round it without contact"); t.set_level(0)
	# rear-end a standing car at speed: both cars must change speed by plausible amounts
	h = _put("North Grove Street", Vector2(0, 0), 0.0); at = h.point - q * 40.0 + lane; p.place(Transform3D(Basis(Vector3.UP, atan2(q.x, q.y)), Vector3(at.x, d.streamer.ground_height(at.x, at.y) + 0.05, at.y))); c = t.add_car(e, true, 0, 0.01, h.s + 4.0); c.v = 0.0; c.next_think = 1e9; c.a = 0.0; await ticks(40)
	p.linear_velocity = f * 14.0; var before := 0.0; var after := 0.0
	for i in 600:
		before = p.linear_velocity.dot(f); await ticks(1)
		if hits[0]: break
	await ticks(12); after = p.linear_velocity.dot(f); check(hits[0] == 1, "hitting a traffic car is a collision"); check(c.state == Traffic.LOOSE and c.body != null, "it becomes a free body")
	var v := c.body.linear_velocity.dot(f); print("  RACE crash: player %.1f -> %.1f m/s, traffic car 0 -> %.1f m/s (%d kg and %d kg)" % [before, after, v, p.mass, c.body.mass]); between(v, 3.0, 11.0, "struck car is pushed off, m/s"); between(after, 1.0, 11.0, "player is slowed, m/s")
	var m0: float = p.mass * before; var m1: float = p.mass * after + c.body.mass * v; between(m1 / m0, 0.8, 1.05, "momentum after over before")
	await ticks(600); check(c.body.linear_velocity.length() < 0.6 and c.xf.origin.y > d.streamer.ground_height(c.xf.origin.x, c.xf.origin.z) - 0.4, "wreck comes to rest on the road"); check(c.xf.basis.y.y > 0.9, "right way up")
	var c2 := t.add_car(e, true, 0, 8.0, h.s - 60.0); c2.next_think = 0.0; p.place(Transform3D(p.global_basis, p.global_position + Vector3(-q.y, 0, q.x) * 14.0)); p.freeze = true; var least := INF
	for i in 120 * 12: await ticks(1); if c2.state == Traffic.DRIVE: least = minf(least, c2.middle().distance_to(c.middle()))
	check(c2.state == Traffic.DRIVE and least > 1.9, "following traffic does not run into the wreck (%.1f m)" % least)
	t.set_level(0)
func _people() -> void:
	await _open_drive(); _put("Rockaway Avenue", Vector2(300, 500), 0.0); var p := d.player; p.global_position.y += 60.0; p.freeze = true; d.input.enabled = false; d.input.car = null; var w := d.walkers; var t := d.traffic; t.set_level(2); t.populate(20.0); w.set_level(2); w.populate()
	check(w.people.size() == Pedestrians.COUNT[2], "%d people about" % w.people.size())
	var on_road := 0; var n := 0; var top := 0.0; var last := {}; var inside := 0; var float_ := 0.0; var close := INF; var still := 0
	for k in 60 * 10:
		await ticks(12)
		for q in w.people:
			n += 1; var h := d.streamer.graph.nearest(q.pos, 20.0)
			if h and LaneNet.RANK.has(h.edge.kind) and h.dist < h.edge.width * 0.5 - 0.6 and q.state == Pedestrians.WALK: on_road += 1
			if last.has(q.id): top = maxf(top, last[q.id].distance_to(q.pos) / 0.1)
			last[q.id] = q.pos; float_ = maxf(float_, absf(q.y - d.streamer.ground_height(q.pos.x, q.pos.y))); if q.v < 0.1: still += 1
			for c in t.cars:
				if q.pos.distance_squared_to(c.middle()) < 9.0 and Geometry2D.is_point_in_polygon(q.pos, _corners(c)): inside += 1
	print("  STREAM people: %d walkers, %.1f%% of the time standing, %.2f%% on the road outside a crossing, crossed %d, %.2f ms per tick" % [w.people.size(), 100.0 * still / n, 100.0 * on_road / n, w.stats.crossed, w.stats.us / 1000.0])
	check(w.stats.crossed >= 3, "%d streets crossed" % w.stats.crossed); check(100.0 * on_road / n < 2.0, "people keep to the pavement"); check(inside == 0, "nobody walks through a moving car (%d)" % inside); check(top < 5.5, "nobody jumps, top speed %.1f m/s" % top); check(float_ < 0.6, "feet stay on the ground (%.2f m)" % float_); check(w.stats.us < 900.0, "cost %.2f ms per tick" % (w.stats.us / 1000.0))
	# a car on the pavement: people jump aside; somebody hit falls and gets up again
	t.set_level(0); w.set_level(0); w.level = 0; p.freeze = false; var h := _put("North Grove Street", Vector2(0, 0), 0.0); var e: RoadGraph.Edge = h.edge; var q: Vector2 = h.dir; var side := Vector2(-q.y, q.x) * Pedestrians.walk_offset(e)
	var a := w.add_person(e, true, true, h.s); a.lat = 0.0; var from: Vector2 = h.point + side - q * 26.0; p.place(Transform3D(Basis(Vector3.UP, atan2(q.x, q.y)), Vector3(from.x, d.streamer.ground_height(from.x, from.y) + 0.2, from.y))); await ticks(20)
	for i in 160: p.linear_velocity = Vector3(q.x * 13.0, p.linear_velocity.y, q.y * 13.0); p.angular_velocity = Vector3.ZERO; await ticks(1)
	check(w.stats.dodged >= 1 and w.stats.knocked == 0, "a walker jumps out of the way of a car at 13 m/s"); w.people.clear()
	a = w.add_person(e, true, true, h.s); a.next_think = 1e12; a.v = 0.0; a.pace = 0.0; p.place(Transform3D(Basis(Vector3.UP, atan2(q.x, q.y)), Vector3(from.x, d.streamer.ground_height(from.x, from.y) + 0.2, from.y))); await ticks(10)
	for i in 420:
		p.linear_velocity = Vector3(q.x * 9.0, p.linear_velocity.y, q.y * 9.0); p.angular_velocity = Vector3.ZERO; await ticks(1)
		if a.state == Pedestrians.DOWN: break
	check(a.state == Pedestrians.DOWN, "somebody who does not look is knocked down"); p.brake = 1.0; a.next_think = 0.0; await ticks(120 * 9); check(a.state == Pedestrians.WALK and a.tilt == 0.0, "and gets up and walks on")
