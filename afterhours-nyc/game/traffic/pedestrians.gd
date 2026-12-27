class_name Pedestrians
extends Node3D
## People on the pavements around the player. They walk round blocks, wait at kerbs, cross with the
## signals or in a gap, step out of the way of cars, and get up again if one hits them.

signal knocked(p: Person)

const COUNT := [0, 16, 30]   # by the Pedestrians setting
const MODELS := 5
const PAVED := ["trunk", "primary", "secondary"]
enum { WALK, WAIT, CROSS, DODGE, DOWN, RISE }

class Person:
	var id := 0
	var model := 0
	var seed := 0.0
	var tint := 0
	var pos := Vector2.ZERO
	var y := 0.0
	var y_to := 0.0
	var h := Vector2(0, 1)     # facing
	var v := 0.0
	var pace := 1.35
	var lat := 0.0             # where on the pavement they like to walk
	var phase := 0.0           # walk cycle, radians
	var amp := 0.0
	var state := WALK
	var t := 0.0               # time in this state
	var path: Array = []       # [Vector2, crosses the road on the way there]
	var edge: RoadGraph.Edge
	var forward := true        # walking from a to b
	var right := true          # on the right-hand pavement, seen in walking direction
	var street: RoadGraph.Edge # being crossed
	var away := Vector2.ZERO
	var throw_v := Vector3.ZERO
	var tilt := 0.0
	var phone := false
	var umbrella := false
	var next_think := 0.0
	var xf := Transform3D.IDENTITY
	var xf_prev := Transform3D.IDENTITY

var graph: RoadGraph
var streamer: WorldStreamer
var traffic: Traffic
var net: LaneNet
var racers: Array = []
var people: Array[Person] = []
var level := 2
var crossing := true
var rain := 0.0
var camera: Camera3D
var stats := {"spawned": 0, "crossed": 0, "dodged": 0, "knocked": 0, "us": 0.0}
var _rng := RandomNumberGenerator.new()
var _near: Array[RoadGraph.Edge] = []
var _near_t := 0.0
var _spawn_t := 0.0
var _time := 0.0
var _id := 0
var _ray := PhysicsRayQueryParameters3D.new()

func setup(s: WorldStreamer, t: Traffic, driven: Array, rng_seed := 11) -> void:
	streamer = s; graph = s.graph; traffic = t; net = t.net; racers = driven; _rng.seed = rng_seed; level = Settings.get_value("pedestrians"); _ray.collision_mask = 1; t.walkers = self

func target_count() -> int: return int(COUNT[level] * lerpf(1.0, 0.6, rain))
func set_level(n: int) -> void:
	level = clampi(n, 0, 2)
	while people.size() > target_count(): people.pop_back()

## Fewer people out in the rain; `rain` 0 to 1.
func set_rain(r: float) -> void: rain = r

func populate(clear := 14.0) -> void:
	_list_near()
	for i in 400:
		if people.size() >= target_count(): break
		_try_spawn(clear, false)

func _focus() -> Vector2: var r: Node3D = racers[0]; return Vector2(r.global_position.x, r.global_position.z)

func _physics_process(dt: float) -> void:
	var t0 := Time.get_ticks_usec(); _time += dt; _near_t -= dt; _spawn_t -= dt
	if _near_t <= 0.0: _near_t = 1.0; _list_near(); _cull()
	if _spawn_t <= 0.0: _spawn_t = 0.25; if people.size() < target_count(): _try_spawn(26.0, true)
	for p in people:
		p.xf_prev = p.xf; p.t += dt
		if _time >= p.next_think: p.next_think = _time + 0.12; _think(p)
		_move(p, dt)
	stats.us = lerpf(stats.us, Time.get_ticks_usec() - t0, 0.02)

# ---- the pavement network

static func walk_offset(e: RoadGraph.Edge) -> float: return e.width * 0.5 + (2.0 if e.kind in PAVED else 2.3)

func _list_near() -> void:
	_near.clear(); var f := _focus()
	for e in graph.edges:
		if LaneNet.RANK.has(e.kind) and e.length > 14.0 and e.at(e.length * 0.5).distance_to(f) < 115.0 + e.length * 0.5: _near.append(e)

## Streets at a node other than `from`, ordered from the one next to the walker's pavement round to
## the far side: turning into the first needs no crossing, each later one means crossing the last.
func fan(from: RoadGraph.Edge, node: int, heading: Vector2, right: bool) -> Array:
	var out := []
	for id in graph.out_edges[node]:
		var e: RoadGraph.Edge = graph.edges[id]
		if e == from or not LaneNet.RANK.has(e.kind) or e.length < 6.0: continue
		var d := e.dir_at(0.0) if e.a == node else -e.dir_at(e.length); out.append([heading.angle_to(d) * (1.0 if right else -1.0), e, d])
	out.sort_custom(func(a, b): return a[0] > b[0]); return out

## Where two pavements meet: the crossing point of two lines, or halfway when nearly parallel.
static func _corner(p: Vector2, d: Vector2, q: Vector2, e: Vector2) -> Vector2:
	if absf(d.cross(e)) < 0.35: return (p + q) * 0.5
	var x: Variant = Geometry2D.line_intersects_line(p, d, q, e); return x if x != null and x.distance_to(p) < 26.0 else (p + q) * 0.5

func _side(e: RoadGraph.Edge, node: int, out_dir: Vector2, right: bool) -> Vector2:
	return graph.nodes[node] + Vector2(-out_dir.y, out_dir.x) * walk_offset(e) * (1.0 if right else -1.0)  # `right` as seen leaving the node

func _plan(p: Person) -> void:
	var n := p.edge.b if p.forward else p.edge.a; var h := p.edge.dir_at(p.edge.length) if p.forward else -p.edge.dir_at(0.0)
	var f := fan(p.edge, n, h, p.right); var mine := _side(p.edge, n, h, p.right)
	if f.is_empty() or not net.bounds.grow(-8.0).has_point(graph.nodes[n]):  # end of the road: turn round
		p.forward = not p.forward; p.right = not p.right; _along(p, -h * 3.0 + mine); return
	var k := 0
	if crossing and f.size() > 1 and net.ways[n] >= 3 and f[0][0] > 0.6 and f[0][1].width < 13.0 and _rng.randf() < 0.45: k = 1
	var c0 := _corner(mine, h, _side(f[0][1], n, f[0][2], p.right), f[0][2])
	if k == 0: p.path.append([c0, false])
	else:
		var c1 := _corner(_side(f[0][1], n, f[0][2], not p.right), f[0][2], _side(f[1][1], n, f[1][2], p.right), f[1][2]); var shift: Vector2 = f[0][2] * 2.2
		if c0.distance_to(c1) > f[0][1].width + 9.0: k = 0; p.path.append([c0, false])
		else: p.street = f[0][1]; p.path.append([c0 + shift, false]); p.path.append([c1 + shift, true]); p.path.append([c1, false])
	p.edge = f[k][1]; p.forward = p.edge.a == n; _along(p, p.path[-1][0])

## Waypoints along the current street, from a point near its start.
func _along(p: Person, from: Vector2) -> void:
	var e := p.edge; var o := walk_offset(e) * (1.0 if p.right else -1.0); var s := 0.0; var d0 := e.dir_at(0.0) if p.forward else -e.dir_at(e.length); var a := e.pts[0] if p.forward else e.pts[-1]
	s = clampf((from - a).dot(d0), 0.0, e.length) + 5.0; var last := e.length - net.half[e.b if p.forward else e.a] - 3.5
	while s < last:
		var q := s if p.forward else e.length - s; var d := e.dir_at(q) * (1.0 if p.forward else -1.0); p.path.append([e.at(q) + Vector2(-d.y, d.x) * (o + p.lat), false]); s += 9.0
	if p.path.is_empty(): p.path.append([from + d0 * 2.0, false])

# ---- population

func _try_spawn(clear: float, hidden: bool) -> bool:
	if _near.is_empty(): return false
	var f := _focus()
	for i in 8:
		var e := _near[_rng.randi() % _near.size()]
		if _rng.randf() > (0.5 if LaneNet.RANK[e.kind] <= 1 else 1.0): continue
		var s := _rng.randf_range(5.0, e.length - 5.0); var c := e.at(s); var d := c.distance_to(f)
		if d < clear or d > 118.0 or not net.bounds.grow(-12.0).has_point(c) or (hidden and d < 80.0 and traffic._seen(c)): continue
		add_person(e, _rng.randf() < 0.5, _rng.randf() < 0.5, s); return true
	return false

func add_person(e: RoadGraph.Edge, forward: bool, right: bool, s: float) -> Person:
	var p := Person.new(); _id += 1; p.id = _id; p.model = _rng.randi() % MODELS; p.seed = _rng.randf(); p.tint = _rng.randi(); p.pace = _rng.randf_range(1.1, 1.65); p.lat = _rng.randf_range(-0.35, 0.35); p.phone = _rng.randf() < 0.16; p.umbrella = _rng.randf() < 0.6
	p.edge = e; p.forward = forward; p.right = right; p.phase = _rng.randf() * TAU; var d := e.dir_at(s) * (1.0 if forward else -1.0); p.h = d; p.pos = e.at(s) + Vector2(-d.y, d.x) * (walk_offset(e) * (1.0 if right else -1.0) + p.lat); p.v = p.pace
	p.y = streamer.ground_height(p.pos.x, p.pos.y) + 0.1; p.y = _ground(p); p.y_to = p.y; _along(p, p.pos); _pose(p); p.xf_prev = p.xf; people.append(p); stats.spawned += 1; return p

func _cull() -> void:
	var f := _focus()
	for i in range(people.size() - 1, -1, -1):
		var d := people[i].pos.distance_to(f)
		if d > 145.0 or (people.size() > target_count() and d > 40.0 and not traffic._seen(people[i].pos)): people.remove_at(i)

# ---- behaviour

func _think(p: Person) -> void:
	p.y_to = _ground(p)
	if p.state >= DOWN: return
	if _danger(p): return
	match p.state:
		WAIT:
			if _may_cross(p): p.state = CROSS; p.t = 0.0
		WALK:
			if p.path.size() < 2: _plan(p)

## Is a car about to go through this person? Then jump aside, off its line.
func _danger(p: Person) -> bool:
	for r in _hazards():
		var q := p.pos - (r[0] as Vector2); var vel: Vector2 = r[1]; var sp := vel.length()
		if sp < 3.0 or q.length_squared() > 900.0: continue
		var t := q.dot(vel) / (sp * sp); if t < -0.05 or t > 1.6: continue
		var miss := q - vel * t
		if miss.length() > 1.9: continue
		var n := vel / sp; var side := Vector2(-n.y, n.x); var s := signf(side.dot(miss)) if miss.length() > 0.15 else (1.0 if p.id % 2 else -1.0)
		if p.state != DODGE: stats.dodged += 1
		p.away = side * s; p.state = DODGE; p.t = 0.0; return true
	return false

## Driven cars, and traffic cars knocked loose: [position, velocity, node].
func _hazards() -> Array:
	var out := []
	for r: VehicleController in racers: if is_instance_valid(r): out.append([Vector2(r.global_position.x, r.global_position.z), Vector2(r.linear_velocity.x, r.linear_velocity.z), r])
	for c in traffic.cars: if c.state == Traffic.LOOSE and c.body: out.append([c.middle(), Vector2(c.body.linear_velocity.x, c.body.linear_velocity.z), c.body])
	return out

func _may_cross(p: Person) -> bool:
	if p.path.is_empty(): return true
	var to: Vector2 = p.path[0][0]; var mid := (p.pos + to) * 0.5; var need := p.pos.distance_to(to) / p.pace; var n := p.street.a if graph.nodes[p.street.a].distance_to(mid) < graph.nodes[p.street.b].distance_to(mid) else p.street.b
	if net.control_at(p.street, n) == LaneNet.SIGNAL:
		var d := p.street.dir_at(minf(12.0, p.street.length)) if n == p.street.a else p.street.dir_at(maxf(0.0, p.street.length - 12.0)); var g := 0 if absf(d.y) >= absf(d.x) else 1
		if LaneNet.signal_state(n, g, traffic.clock) != 0 or LaneNet.signal_state(n, g, traffic.clock + need * 0.8) != 0: return false
	var near := to - p.pos; var along := near.normalized()
	for t in traffic.things:
		if t.owner is Person: continue
		var sp: float = t.vel.length(); var q: Vector2 = mid - t.p
		if q.length() < 4.5: return false
		if sp > 1.0 and q.length() < sp * (need + 1.5) + 3.0 and q.dot(t.vel) > 0.0 and absf(t.vel.normalized().dot(along)) < 0.75: return p.t > 14.0 and q.length() > sp * 2.6 + 6.0
	return true

## Tell drivers about people on the road.
func road_things(out: Array) -> void:
	for p in people:
		if p.state != CROSS and p.state != DODGE and p.state != DOWN: continue
		var t := Traffic.Thing.new(); t.p = p.pos; t.h = p.h * p.v * 0.7; t.vel = p.h * p.v; t.r = 0.35; t.owner = p; out.append(t)

# ---- movement, every tick

func _move(p: Person, dt: float) -> void:
	if p.state >= DOWN: _fallen(p, dt); _pose(p); return
	var want := p.pace; var dir := p.h
	match p.state:
		WAIT: want = 0.0
		DODGE:
			want = 4.6; dir = p.away
			if p.t > 0.75: p.state = WALK; p.t = 0.0
		_:
			if p.path:
				var to: Vector2 = p.path[0][0] - p.pos; var d := to.length()
				if d < 0.5 or (d < 1.6 and to.dot(p.h) < 0.0):
					var was_cross: bool = p.path[0][1]; p.path.pop_front()
					if was_cross: p.state = WALK; p.t = 0.0; stats.crossed += 1
					if p.path and p.path[0][1]: p.state = WAIT; p.t = 0.0; dir = (p.path[0][0] - p.pos).normalized()
				else: dir = to / d
			if p.state == CROSS: want = maxf(1.55, p.pace)
	for o in people:  # make room for each other, keeping right
		if o == p: continue
		var q := o.pos - p.pos; if absf(q.x) > 1.3 or absf(q.y) > 1.3: continue
		var d := maxf(q.length(), 0.05)
		if d < 1.2 and q.dot(p.h) > 0.0: dir = (dir + Vector2(-p.h.y, p.h.x) * (1.2 - d) * 0.8).normalized(); if d < 0.6: want *= 0.6
	p.v = move_toward(p.v, want, dt * (9.0 if p.state == DODGE else 2.6)); var turn := p.h.angle_to(dir); p.h = p.h.rotated(clampf(turn, -dt * (12.0 if p.state == DODGE else 4.5), dt * (12.0 if p.state == DODGE else 4.5)))
	if absf(turn) > 1.2 and p.state != DODGE: p.v = minf(p.v, 0.5)
	p.pos += p.h * p.v * dt; p.y = lerpf(p.y, p.y_to, minf(1.0, dt * 9.0)); gait(p, dt); _touch(p); _pose(p)

## Walk cycle matched to speed so that feet do not slide.
static func gait(p: Person, dt: float) -> void:
	p.amp = move_toward(p.amp, clampf(p.v / 1.4, 0.0, 1.0) + clampf((p.v - 1.8) / 2.8, 0.0, 1.0), dt * 5.0); p.phase = fmod(p.phase + p.v * dt * TAU / lerpf(1.1, 2.6, clampf(p.v / 4.0, 0.0, 1.0)), TAU)

func _touch(p: Person) -> void:
	for r: VehicleController in racers:
		if not is_instance_valid(r) or absf(r.global_position.x - p.pos.x) > 3.4 or absf(r.global_position.z - p.pos.y) > 3.4 or r.global_position.y > p.y + 1.8: continue
		var q := r.global_transform.affine_inverse() * Vector3(p.pos.x, p.y + 0.6, p.pos.y); var ox := 1.12 - absf(q.x); var oz := 2.38 - absf(q.z)
		if ox <= 0.0 or oz <= 0.0: continue
		var push := Vector3(signf(q.x) * ox, 0, 0) if ox < oz else Vector3(0, 0, signf(q.z) * oz); push = r.global_basis * push; p.pos += Vector2(push.x, push.z)
		var rel := r.linear_velocity; var n := push.normalized(); var hit := rel.dot(n)
		if hit > 2.2:
			p.state = DOWN; p.t = 0.0; p.throw_v = rel * 0.75 + n * hit * 0.25 + Vector3.UP * clampf(hit * 0.22, 0.6, 3.2); p.h = Vector2(-n.x, -n.z).normalized(); stats.knocked += 1; r.apply_impulse(-n * hit * 72.0, r.global_basis * Vector3(q.x, 0.2, q.z)); knocked.emit(p)

## Thrown, sliding to a stop, lying a moment, getting up. Nobody stays down.
func _fallen(p: Person, dt: float) -> void:
	p.amp = move_toward(p.amp, 0.0, dt * 4.0); p.v = 0.0
	if p.state == DOWN:
		p.throw_v.y -= 9.8 * dt; p.pos += Vector2(p.throw_v.x, p.throw_v.z) * dt; p.y += p.throw_v.y * dt; p.tilt = move_toward(p.tilt, 1.0, dt * 3.2)
		if p.y < p.y_to: p.y = p.y_to; p.throw_v.y = 0.0; var k := maxf(0.0, 1.0 - dt * 6.0 / maxf(0.6, Vector2(p.throw_v.x, p.throw_v.z).length())); p.throw_v.x *= k; p.throw_v.z *= k
		if p.t > 5.5: p.state = RISE; p.t = 0.0
	else:
		p.tilt = move_toward(p.tilt, 0.0, dt * 0.7); p.y = lerpf(p.y, p.y_to, minf(1.0, dt * 9.0))
		if p.tilt <= 0.0: p.state = WALK; p.t = 0.0; p.pace = 1.6; p.path.clear(); _rejoin(p)

## Back to the nearest pavement after being thrown or chased off it.
func _rejoin(p: Person) -> void:
	var h := graph.nearest(p.pos, 40.0)
	if h.is_empty() or not LaneNet.RANK.has(h.edge.kind): _along(p, p.pos); return
	p.edge = h.edge; var side: float = (h.dir as Vector2).cross(p.pos - h.point); p.right = (side > 0.0) == p.forward; _along(p, p.pos)

func _pose(p: Person) -> void:
	var f := Vector3(p.h.x, 0, p.h.y); var b := Basis(Vector3.UP.cross(f), Vector3.UP, f)
	if p.tilt > 0.0: b = b * Basis(Vector3.RIGHT, -p.tilt * p.tilt * (3.0 - 2.0 * p.tilt) * PI * 0.48)
	p.xf = Transform3D(b, Vector3(p.pos.x, p.y + p.tilt * 0.10, p.pos.y))

func _ground(p: Person) -> float:
	_ray.from = Vector3(p.pos.x, p.y + 1.0, p.pos.y); _ray.to = Vector3(p.pos.x, p.y - 3.0, p.pos.y); var h := get_world_3d().direct_space_state.intersect_ray(_ray)
	if h.is_empty(): return streamer.ground_height(p.pos.x, p.pos.y) + 0.1
	return h.position.y if h.collider.get_meta(&"surface", &"solid") != &"solid" else p.y_to if p.y_to != 0.0 else p.y
