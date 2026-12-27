class_name Traffic
extends Node3D
## Everyday cars on the public roads around the player. Each follows its lane, keeps its distance
## (intelligent driver model), obeys signals and stop signs, gives way at junctions, brakes for
## anything in its path and drives round a blocked lane. Runs headless; TrafficView draws it.

signal honk(car: Car)
signal stuck(car: Car)
signal crashed(car: Car, speed: float)

const TYPES := [ # length, width, height, kg, wheelbase, share, as built in tools/blender/build_vehicles.py
	[4.70, 1.82, 1.46, 1480.0, 2.82, 0.38], [4.65, 1.88, 1.72, 1840.0, 2.79, 0.32], [4.10, 1.76, 1.50, 1230.0, 2.46, 0.18], [5.20, 1.98, 2.05, 2150.0, 3.12, 0.12]]
const COUNT := [0, 14, 28, 44]  # by the Traffic setting
const NOSE := 0.95              # front axle to bumper
const NEAR := 55.0              # cars this close to a driven car get a physical body
const THINK := 0.1

enum { DRIVE, LOOSE }
class Car:
	var id := 0
	var type := 0
	var tint := 0
	var leg: LaneNet.Leg
	var next: LaneNet.Leg
	var s := 0.0      # front axle along the leg
	var v := 0.0
	var a := 0.0
	var keen := 1.0   # share of the speed limit this driver likes
	var side := 0.0   # sideways shift while passing an obstacle, right positive
	var side_to := 0.0
	var front := Vector2.ZERO
	var rear := Vector2.ZERO
	var yf := 0.0
	var yr := 0.0
	var yf_to := 0.0
	var yr_to := 0.0
	var go := false        # admitted to the junction ahead
	var inside := -1       # junction being crossed
	var wait := 0.0        # time standing
	var halted := 0.0      # time stopped at a stop line
	var blocker: Variant = null
	var steer := 0.0
	var roll := 0.0
	var state := DRIVE
	var loose_t := 0.0
	var hit_speed := 0.0
	var body: TrafficBody
	var xf := Transform3D.IDENTITY
	var xf_prev := Transform3D.IDENTITY
	var next_think := 0.0
	var horn := 0.0
	var dead := false
	func dims() -> Array: return TYPES[type]
	func heading() -> Vector2: return (front - rear).normalized()
	func middle() -> Vector2: return Vector2(xf.origin.x, xf.origin.z)
	func braking() -> bool: return state == LOOSE or a < -0.6 or v < 0.15

class Thing:  # anything a driver must not hit
	var p: Vector2
	var h: Vector2     # half length along its heading
	var vel: Vector2
	var r := 0.9       # half width
	var owner: Variant

var net := LaneNet.new()
var streamer: WorldStreamer
var racers: Array = []      # VehicleControllers
var walkers: Pedestrians
var cars: Array[Car] = []
var level := 2
var clock := 0.0
var clock_from: Callable    # the sky's clock, so cars see the lamps the player sees
var camera: Camera3D
var night := 0.0            # 0 day to 1 night, for lamps
var things: Array[Thing] = []
var stats := {"spawned": 0, "removed": 0, "stuck": 0, "crashes": 0, "us": 0.0}
var _rng := RandomNumberGenerator.new()
var _inside := {}          # node -> cars crossing it
var _arriving := {}        # node -> cars heading for it
var _time := 0.0
var _spawn_t := 0.0
var _things_t := 0.0
var _id := 0
var _bodies: Array[TrafficBody] = []
var _here := PackedInt32Array()  # ways along the street being driven, and when they were listed
var _here_t := -1.0
var _ray := PhysicsRayQueryParameters3D.new()

func setup(s: WorldStreamer, driven: Array, rng_seed := 7) -> void:
	streamer = s; racers = driven; _rng.seed = rng_seed; net.setup(s.graph, Barriers.playable(s.manifest)); level = Settings.get_value("traffic"); _ray.collision_mask = 1; process_physics_priority = -5

func target_count() -> int: return COUNT[level]

func set_level(n: int) -> void:
	level = clampi(n, 0, 3)
	while cars.size() > target_count(): _remove(cars[-1])

## Fill the streets at once, for the start of a session: nothing closer than `clear` metres.
func populate(clear := 45.0) -> void:
	_scan()
	for i in 900:
		if cars.size() >= target_count(): break
		if _try_spawn(clear, false): _scan()

func _physics_process(dt: float) -> void:
	var t0 := Time.get_ticks_usec(); _time += dt; clock = clock_from.call() if clock_from.is_valid() else fmod(_time, 5600.0)
	_things_t -= dt
	if _things_t <= 0.0: _things_t = 0.05; _scan()
	_spawn_t -= dt
	if _spawn_t <= 0.0: _spawn_t = 0.2; _cull(); if cars.size() < target_count(): _try_spawn(70.0, true)
	for c in cars:
		c.xf_prev = c.xf
		if c.state == LOOSE: _loose(c, dt); continue
		if _time >= c.next_think: c.next_think = _time + THINK; _think(c)
		_move(c, dt)
	for i in range(cars.size() - 1, -1, -1): if cars[i].dead: _remove(cars[i])
	stats.us = lerpf(stats.us, Time.get_ticks_usec() - t0, 0.02)

func _focus() -> Vector2: var r: Node3D = racers[0]; return Vector2(r.global_position.x, r.global_position.z)

func _seen(p: Vector2) -> bool:
	if camera and camera.is_inside_tree(): return camera.is_position_in_frustum(Vector3(p.x, streamer.ground_height(p.x, p.y) + 1.0, p.y))
	var f: Vector3 = racers[0].global_basis.z; return Vector2(f.x, f.z).dot(p - _focus()) > 0.0

# ---- population

## Half of the new cars go on the player's own street, so that a main road feels like one.
func _pick_way(f: Vector2) -> int:
	if _time > _here_t:
		_here_t = _time + 1.0; _here.clear(); var h := net.graph.nearest(f, 40.0); var street: String = h.edge.street if h else ""
		if street:
			for code in net.usable:
				var e := net.graph.edges[code >> 1]
				if e.street == street and e.at(e.length * 0.5).distance_to(f) < 260.0: _here.append(code)
	return _here[_rng.randi() % _here.size()] if _here and _rng.randf() < 0.5 else net.usable[_rng.randi() % net.usable.size()]

func _try_spawn(clear: float, hidden: bool) -> bool:
	if net.usable.is_empty(): return false
	var f := _focus()
	for i in 14:
		var code := _pick_way(f); var e := net.graph.edges[code >> 1]; var s := _rng.randf_range(4.0, e.length - 4.0); var p := e.at(s); var d := p.distance_to(f)
		if d < clear or d > 240.0 or not net.bounds.grow(-25.0).has_point(p): continue
		if _rng.randf() > [0.1, 0.35, 0.8, 1.0, 1.0][LaneNet.RANK[e.kind]]: continue
		if hidden and d < 175.0 and _seen(p): continue
		var c := add_car(e, code & 1, _rng.randi() % LaneNet.lanes_per_way(e), 0.0, s); var at := c.middle()  # not quite `p`: a car starts clear of the junctions
		if things.any(func(t): return t.p.distance_squared_to(at) < 230.0): _remove(c); stats.spawned -= 1; stats.removed -= 1; continue
		return true
	return false

## Put a car on a street. `along` is measured from the edge's start point.
func add_car(e: RoadGraph.Edge, forward: bool, lane: int, speed := 0.0, along := -1.0) -> Car:
	var c := Car.new(); _id += 1; c.id = _id; c.tint = _rng.randi() % PropLibrary.PAINT.size(); c.keen = _rng.randf_range(0.86, 1.12)
	var pick := _rng.randf()
	for i in TYPES.size(): pick -= TYPES[i][5]; c.type = i; if pick < 0.0: break
	c.leg = net.leg(e, forward, lane)
	if along >= 0.0: c.s = clampf((along if forward else e.length - along) - (e.length - c.leg.length) * 0.5, 0.5, maxf(0.5, c.leg.length - 6.0))
	c.v = speed if speed > 0.0 else minf(c.leg.limit[c.leg.index(c.s)] * 0.8, sqrt(4.4 * maxf(0.0, c.leg.length - NOSE - c.s - 0.8))); _choose(c)  # slow enough to stop at the line
	c.front = c.leg.at(c.s); c.rear = c.front - c.leg.dir(c.s) * TYPES[c.type][4]; c.yf = _ground(c.front, streamer.ground_height(c.front.x, c.front.y)); c.yr = _ground(c.rear, c.yf); c.yf_to = c.yf; c.yr_to = c.yr
	_arrive(c); _pose(c, 0.0); c.xf_prev = c.xf; cars.append(c); c.next_think = _time + _rng.randf() * THINK; stats.spawned += 1
	return c

func _cull() -> void:
	var f := _focus()
	for c in cars:
		var d := c.middle().distance_to(f); var hidden := d > 60.0 and (d > 200.0 or not _seen(c.middle()))
		if d > 290.0: c.dead = true
		elif c.state == LOOSE and hidden and c.loose_t > 20.0: c.dead = true
		elif c.state == DRIVE and hidden and c.wait > 45.0: c.dead = true; stats.stuck += 1; stuck.emit(c)
		elif hidden and c.next == null and c.v < 0.5: c.dead = true

func _remove(c: Car) -> void:
	if c.body: _give_back(c)
	_leave(c); (_arriving.get(c.leg.node, []) as Array).erase(c); cars.erase(c); c.dead = true; stats.removed += 1

func _choose(c: Car) -> void:
	var o := net.exits(c.leg); c.next = null
	if o.is_empty(): return
	var w := PackedFloat32Array()
	for x in o: w.append((3.0 if x[2] == 0 else 1.0) * (0.6 + LaneNet.RANK[x[0].kind]))
	var x: Array = o[_rng.rand_weighted(w)]; var per := LaneNet.lanes_per_way(x[0]); var lane := c.leg.lane if x[2] == 0 else per - 1 if x[2] == 1 else 0
	c.next = net.leg(x[0], x[1], lane, c.leg, x[2])

func _arrive(c: Car) -> void:
	if not _arriving.has(c.leg.node): _arriving[c.leg.node] = []
	_arriving[c.leg.node].append(c)
func _leave(c: Car) -> void:
	if c.inside >= 0: (_inside.get(c.inside, []) as Array).erase(c); c.inside = -1

# ---- perception

func _scan() -> void:
	things.clear()
	for c in cars:
		var t := Thing.new(); var h := c.heading(); t.p = c.middle(); t.r = TYPES[c.type][1] * 0.5; t.owner = c
		if c.state == LOOSE: h = Vector2(c.xf.basis.z.x, c.xf.basis.z.z); t.vel = Vector2(c.body.linear_velocity.x, c.body.linear_velocity.z) if c.body else Vector2.ZERO
		else: t.vel = h * c.v
		t.h = h * (TYPES[c.type][0] * 0.5 - t.r * 0.6); things.append(t)
	for r: VehicleController in racers:
		if not is_instance_valid(r): continue
		var t := Thing.new(); var h := Vector2(r.global_basis.z.x, r.global_basis.z.z); t.vel = Vector2(r.linear_velocity.x, r.linear_velocity.z); t.p = Vector2(r.global_position.x, r.global_position.z) + t.vel * 0.25; t.h = h * 1.7 + t.vel * 0.25 * signf(h.dot(t.vel) + 0.001); t.r = 0.95; t.owner = r; things.append(t)
	if walkers: walkers.road_things(things)

## Point `d` metres ahead of the front bumper, on this leg or the next.
func _ahead(c: Car, d: float, side: float) -> Vector2:
	var s := c.s + NOSE + d; var l := c.leg
	if s > l.length and c.next: s -= l.length; l = c.next
	var p := l.at(minf(s, l.length))
	if s > l.length: p += l.dir(l.length) * (s - l.length)
	if side != 0.0: var q := l.dir(minf(s, l.length)); p += Vector2(-q.y, q.x) * side
	return p

## First thing on the path: [free distance, its speed along the path, owner] or [].
func _look(c: Car, reach: float, side: float) -> Array:
	var f := c.front; var near: Array[Thing] = []; var h := c.heading(); var rr := (reach + 8.0) * (reach + 8.0)
	for t in things:
		if is_same(t.owner, c): continue
		var q := t.p - f
		if q.length_squared() < rr and q.dot(h) > -7.0: near.append(t)
	if near.is_empty(): return []
	var hw: float = TYPES[c.type][1] * 0.5; var d := 0.0
	while d < reach:
		var p := _ahead(c, d, lerpf(c.side, side, clampf((d + NOSE) / 4.6, 0.0, 1.0)))
		for t in near:
			var q := Geometry2D.get_closest_point_to_segment(p, t.p - t.h, t.p + t.h); var lim := hw + t.r + (0.45 if t.r < 0.5 else 0.12)
			if q.distance_squared_to(p) < lim * lim: var dir := (_ahead(c, d + 1.0, 0.0) - _ahead(c, d, 0.0)).normalized(); return [maxf(0.0, d - t.r), t.vel.dot(dir), t.owner]
		d += 1.6
	return []

# ---- decisions, ten times a second

func _think(c: Car) -> void:
	var l := c.leg; var want := _limit(c); var reach := clampf(c.v * 2.4 + 10.0, 12.0, 48.0); var hit := _look(c, reach, c.side_to)
	var acc := 1.7 * (1.0 - pow(c.v / maxf(want, 0.5), 4.0)); c.blocker = null
	if c.v > want + 0.5: acc = maxf(-3.2, (want - c.v) * 1.4)
	if hit:
		var mine := true
		if hit[2] is Car and c.wait > 4.0 and is_same(hit[2].blocker, c) and c.id < hit[2].id: mine = false  # two cars waiting for each other: the older goes
		var odd: bool = absf(hit[1]) < 0.5 and (hit[2] is VehicleController or (hit[2] is Car and hit[2].state == LOOSE))  # leave room to steer out
		if mine: acc = minf(acc, _follow(c.v, want, hit[0], hit[1], 4.8 if odd and c.side_to == 0.0 else 2.0)); c.blocker = hit[2]
	_pass(c, hit, reach)
	var stop := _stop_at(c)
	if stop < INF: acc = minf(acc, _follow(c.v, want, maxf(0.0, stop), 0.0, 0.4))
	c.a = clampf(acc, -8.0, 2.4)
	c.wait = c.wait + THINK if c.v < 0.25 else 0.0
	if c.blocker is VehicleController and c.wait > 2.5 and _time > c.horn: c.horn = _time + _rng.randf_range(5.0, 11.0); honk.emit(c)
	elif c.blocker is VehicleController and c.a < -5.0 and c.v > 5.0 and _time > c.horn: c.horn = _time + 4.0; honk.emit(c)
	c.yf_to = _ground(c.front, c.yf); c.yr_to = _ground(c.rear, c.yr)

static func _follow(v: float, want: float, gap: float, lead: float, s0 := 2.0) -> float:
	lead = maxf(lead, 0.0); var need := s0 + maxf(0.0, v * 1.25 + v * (v - lead) / (2.0 * sqrt(1.7 * 2.6))); return 1.7 * (1.0 - pow(v / maxf(want, 0.5), 4.0) - pow(need / maxf(gap, 0.15), 2.0))

## Speed allowed now, given every bend within braking distance.
func _limit(c: Car) -> float:
	var out := 40.0; var look := c.v * c.v / 3.4 + 6.0; var l := c.leg; var i := l.index(c.s); var base := 0.0
	for pass_ in 2:
		while i < l.pts.size():
			var d := maxf(0.0, base + l.cum[i] - c.s)
			if d > look: return out
			out = minf(out, sqrt(l.limit[i] * l.limit[i] * c.keen * c.keen + 3.4 * d)); i += 1
		base = c.leg.length; l = c.next; i = 0
		if l == null: break
	return out

## Go round something that has stood in the lane for a while, when the other side is free.
func _pass(c: Car, hit: Array, reach: float) -> void:
	if c.side_to != 0.0:
		if c.wait > 5.0 or _look(c, 16.0, 0.0).is_empty(): c.side_to = 0.0
		return
	if hit.is_empty() or c.wait < 4.0 or hit[0] > 9.0 or absf(hit[1]) > 0.5 or c.leg.length - c.s < 14.0: return
	var o: Variant = hit[2]
	if o is Car and o.state != LOOSE: return
	for side: float in ([-2.9, 2.9] if LaneNet.lanes_per_way(c.leg.edge) > 1 and c.leg.lane > 0 or not c.leg.edge.oneway else [2.9, -2.9]):
		var off := LaneNet.lane_offset(c.leg.edge, c.leg.lane) + side
		if absf(off) > c.leg.edge.width * 0.5 - 1.2: continue
		if _look(c, 34.0, side).is_empty(): c.side_to = side; return

## Distance at which the car has to stand, INF when it may carry on.
func _stop_at(c: Car) -> float:
	var l := c.leg; var d := l.length - NOSE - c.s
	if not net.bounds.has_point(_ahead(c, 9.0, 0.0)): c.next = null; return 0.5  # road block at the edge of the map
	if c.next == null: return d
	if net.ways[l.node] < 3: return INF
	if c.go:  # let in, but held up before the line: ask again when the light has changed
		var light := LaneNet.signal_state(l.node, l.group, clock) if l.control == LaneNet.SIGNAL else 2
		if light == 2 or d < (c.v * c.v / 5.6 + 0.6 if light == 1 else c.v * c.v / 13.0 + 0.1): return INF
		c.go = false; _leave(c)
	if d > c.v * c.v / 4.0 + 13.0: return INF
	if l.control == LaneNet.STOP:
		if c.v < 0.35 and d < 3.0: c.halted += THINK
		if c.halted < 0.7: return d
	if not _may_enter(c, d): return d
	c.go = true; _leave(c); c.inside = l.node
	if not _inside.has(l.node): _inside[l.node] = []
	_inside[l.node].append(c); return INF

func _may_enter(c: Car, d: float) -> bool:
	var n := c.leg.node
	if c.leg.control == LaneNet.SIGNAL:
		var st := LaneNet.signal_state(n, c.leg.group, clock)
		if st == 0 or (st == 1 and d > c.v * c.v / 6.4): return false
	for o: Car in _inside.get(n, []):
		if o == c or o.state == LOOSE: continue
		if o.leg.edge == c.leg.edge and o.leg.node == n: continue  # same approach: just follow
		var path := o.leg if o.leg.from_node == n else o.next
		if path and LaneNet.conflict(c.next, path): return false
	if c.wait < 9.0:
		var mine := _claim(c, d)
		for o: Car in _arriving.get(n, []):
			if o == c or o.next == null or o.state == LOOSE or o.leg.edge == c.leg.edge: continue
			if o.leg.control == LaneNet.SIGNAL and LaneNet.signal_state(n, o.leg.group, clock) == 0: continue
			var od := o.leg.length - NOSE - o.s; var eta := od / maxf(o.v, 1.5)
			if eta < 4.2 and _claim(o, od) > mine and LaneNet.conflict(c.next, o.next): return false
	if c.leg.control != LaneNet.SIGNAL or c.next.turn != 0:  # give way to driven cars bearing down on the junction
		var at := net.graph.nodes[n]
		for r: VehicleController in racers:
			var q := at - Vector2(r.global_position.x, r.global_position.z); var vel := Vector2(r.linear_velocity.x, r.linear_velocity.z); var sp := vel.length()
			if sp > 2.0 and q.length() < sp * 3.4 + 4.0 and q.dot(vel) > 0.0 and vel.normalized().dot(c.heading()) < 0.7: return false
	# do not stop in the middle of the junction
	for o in cars:
		if o != c and o.leg.edge == c.next.edge and o.leg.forward == c.next.forward and o.leg.lane == c.next.lane and o.v < 1.0 and o.s - TYPES[o.type][0] < o.leg.turn_len + 3.0: return false
	return true

## Right of way. Bigger wins: no sign over a stop sign, big street over small, straight on over left; then first come.
func _claim(c: Car, d: float) -> float:
	return (0.0 if c.leg.control == LaneNet.STOP else 100.0) + (0.0 if c.leg.control == LaneNet.SIGNAL else LaneNet.RANK[c.leg.edge.kind] * 10.0) + (0.0 if c.next.turn < 0 else 5.0) + clampf(4.0 - d * 0.02, 0.0, 4.0) - fmod(c.id * 0.0001, 0.01) + minf(c.halted, 3.0) * 0.3

# ---- movement, every tick

func _move(c: Car, dt: float) -> void:
	c.v = maxf(0.0, c.v + c.a * dt)
	if c.v < 0.05 and c.a < 0.05: c.v = 0.0
	c.s += c.v * dt; c.roll = fmod(c.roll + c.v * dt / 0.34, TAU); c.side = move_toward(c.side, c.side_to, dt * minf(2.6, c.v * 0.62))
	if c.inside >= 0 and c.leg.from_node == c.inside and c.s > c.leg.turn_len + TYPES[c.type][4] + 0.6: _leave(c)
	if c.s >= c.leg.length:
		if c.next == null: c.s = c.leg.length; c.v = 0.0
		else: (_arriving[c.leg.node] as Array).erase(c); c.s -= c.leg.length; c.leg = c.next; c.go = false; c.halted = 0.0; _arrive(c); _choose(c)
	_pose(c, dt)

func _pose(c: Car, dt: float) -> void:
	var l := c.leg; var i := l.index(c.s); var step := l.cum[i + 1] - l.cum[i]; var d := (l.pts[i + 1] - l.pts[i]) / step
	c.front = l.pts[i] + d * (c.s - l.cum[i])
	if c.side != 0.0: c.front += Vector2(-d.y, d.x) * c.side
	var wb: float = TYPES[c.type][4]; var h := (c.front - c.rear).normalized(); c.rear = c.front - h * wb  # the rear axle follows the front, as on a real car
	c.steer = lerpf(c.steer, clampf(-h.angle_to(d), -0.6, 0.6), minf(1.0, dt * 8.0))
	var k := minf(1.0, dt * 7.0); c.yf = lerpf(c.yf, c.yf_to, k); c.yr = lerpf(c.yr, c.yr_to, k)
	var z := Vector3(h.x * wb, c.yf - c.yr - c.a * 0.006, h.y * wb).normalized(); var x := Vector3.UP.cross(z).normalized()
	c.xf = Transform3D(Basis(x, z.cross(x), z), Vector3((c.front.x + c.rear.x) * 0.5, (c.yf + c.yr) * 0.5, (c.front.y + c.rear.y) * 0.5))
	_embody(c, Vector3(h.x, 0, h.y) * c.v)

func _embody(c: Car, vel: Vector3) -> void:
	var near := false
	for r: VehicleController in racers:
		var q := r.global_position - c.xf.origin
		if q.x * q.x + q.z * q.z < NEAR * NEAR: near = true; break
	if near and c.body == null:
		c.body = _bodies.pop_back() if _bodies else _new_body(); var t: Array = TYPES[c.type]; c.body.shape_as(Vector3(t[1], t[2], t[0]), t[3]); add_child(c.body); c.body.hold(c.xf, vel); c.body.struck.connect(_on_struck.bind(c), CONNECT_ONE_SHOT)
	elif not near and c.body: _give_back(c)
	elif c.body: c.body.target = c.xf; c.body.target_v = vel

func _new_body() -> TrafficBody: return TrafficBody.new()
func _give_back(c: Car) -> void:
	for q in c.body.struck.get_connections(): c.body.struck.disconnect(q.callable)
	remove_child(c.body); _bodies.append(c.body); c.body = null

func _exit_tree() -> void:
	for b in _bodies: b.free()
	_bodies.clear()

func _ground(p: Vector2, was: float) -> float:
	_ray.from = Vector3(p.x, was + 1.6, p.y); _ray.to = Vector3(p.x, was - 4.0, p.y); var h := get_world_3d().direct_space_state.intersect_ray(_ray)
	if h.is_empty(): return was if absf(was - streamer.ground_height(p.x, p.y)) < 3.0 else streamer.ground_height(p.x, p.y)
	return h.position.y if h.collider.get_meta(&"surface", &"solid") != &"solid" else was

# ---- after a collision

func _on_struck(_by: Node3D, speed: float, c: Car) -> void:
	c.state = LOOSE; c.loose_t = 0.0; c.hit_speed = speed; stats.crashes += 1; _leave(c); c.go = false; crashed.emit(c, speed)

func _loose(c: Car, dt: float) -> void:
	c.loose_t += dt; c.xf = c.body.global_transform; c.v = 0.0; c.a = 0.0
	if c.loose_t < 2.5 or c.body.linear_velocity.length() > 0.4: return
	# a light knock: drive on, if the car still stands in its lane
	var p := c.middle(); var h := Vector2(c.xf.basis.z.x, c.xf.basis.z.z).normalized(); var s := clampf(c.s, 0.0, c.leg.length); var off: Vector2 = (p + h * TYPES[c.type][4] * 0.5) - c.leg.at(s); var d := c.leg.dir(s)
	if c.hit_speed < 5.0 and c.xf.basis.y.y > 0.97 and h.dot(d) > 0.94 and absf(off.dot(Vector2(-d.y, d.x))) < 1.3:
		c.state = DRIVE; c.s = clampf(s + off.dot(d), 0.0, c.leg.length); c.side = off.dot(Vector2(-d.y, d.x)); c.side_to = 0.0; c.wait = 0.0; c.rear = p - h * TYPES[c.type][4] * 0.5; c.yf = c.xf.origin.y; c.yr = c.yf
		c.body.hold(c.xf, Vector3.ZERO); c.body.struck.connect(_on_struck.bind(c), CONNECT_ONE_SHOT)
