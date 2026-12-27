class_name RoadGraph
extends RefCounted
## Drivable road network of one area: nearest-road queries, look-ahead over every branch for
## streaming, and routing for races and traffic. Positions are Vector2(x, z) in world metres.

const BIN := 32.0

## Shortest path that prefers through roads to back streets and car parks.
class RoadStar extends AStar2D:
	var cost := {}
	func _compute_cost(a: int, b: int) -> float: return cost.get(Vector2i(a, b), 1e6)

class Edge:
	var id := 0
	var a := 0
	var b := 0
	var pts: PackedVector2Array
	var cum: PackedFloat32Array  # distance along at each point
	var width := 8.0
	var lanes := 2
	var oneway := false
	var kind := ""
	var street := ""
	var mph := 30.0
	var length := 0.0
	var control_a := 0  # met by a driver arriving at a or at b: 0 nothing, 1 stop sign, 2 signal
	var control_b := 0

	func at(s: float) -> Vector2:
		var i := clampi(cum.bsearch(s) - 1, 0, pts.size() - 2)
		var d := cum[i + 1] - cum[i]
		return pts[i].lerp(pts[i + 1], clampf((s - cum[i]) / d, 0.0, 1.0) if d > 0.001 else 0.0)
	func dir_at(s: float) -> Vector2:
		var i := clampi(cum.bsearch(s) - 1, 0, pts.size() - 2)
		return (pts[i + 1] - pts[i]).normalized()

var nodes: PackedVector2Array
var node_y: PackedFloat32Array
var junction: PackedByteArray
var signalled: PackedByteArray
var edges: Array[Edge] = []
var out_edges: Array = []  # node -> Array of edge ids that touch it
var _bins := {}
var _astar := RoadStar.new()
var _main: PackedInt32Array  # nodes on real streets, not car-park aisles
var _pair := {}

static func load_area(area: String) -> RoadGraph:
	var g := RoadGraph.new()
	g._build(VehicleSpec.read_json("res://data/world/%s/graph.json" % area))
	return g

func _build(d: Dictionary) -> void:
	for n in d.nodes:
		nodes.append(Vector2(n[0], n[1])); node_y.append(n[2]); junction.append(int(n[3])); signalled.append(int(n[4])); out_edges.append([])
		_astar.add_point(nodes.size() - 1, nodes[-1])
	for q in d.edges:
		var e := Edge.new(); e.id = edges.size(); e.a = int(q.a); e.b = int(q.b)
		for i in range(0, q.p.size(), 2): e.pts.append(Vector2(q.p[i], q.p[i + 1]))
		if e.pts.size() < 2: continue
		e.cum.append(0.0)
		for i in range(1, e.pts.size()): e.cum.append(e.cum[-1] + e.pts[i].distance_to(e.pts[i - 1]))
		e.length = e.cum[-1]; e.width = q.w; e.lanes = int(q.n); e.oneway = bool(q.o); e.kind = q.c; e.street = q.s if q.s else ""; e.mph = q.v; e.control_a = int(q.k[0]) if q.has("k") else 0; e.control_b = int(q.k[1]) if q.has("k") else 0
		edges.append(e); out_edges[e.a].append(e.id)
		if e.b != e.a: out_edges[e.b].append(e.id)
		for i in e.pts.size() - 1:
			var lo := e.pts[i].min(e.pts[i + 1]); var hi := e.pts[i].max(e.pts[i + 1])
			for bx in range(floori(lo.x / BIN), floori(hi.x / BIN) + 1):
				for bz in range(floori(lo.y / BIN), floori(hi.y / BIN) + 1):
					var k := Vector2i(bx, bz)
					if not _bins.has(k): _bins[k] = PackedInt32Array()
					_bins[k].append(e.id * 1024 + i)
		if e.a != e.b:
			_link(e.a, e.b, e)
			if not e.oneway: _link(e.b, e.a, e)

	for n in nodes.size():
		for id in out_edges[n]:
			if edges[id].kind not in ["service", "unknown"]: _main.append(n); break

func _link(a: int, b: int, e: Edge) -> void:
	var k := Vector2i(a, b)
	if not _pair.has(k) or e.length < edges[_pair[k]].length: _pair[k] = e.id
	_astar.cost[k] = edges[_pair[k]].length * {"service": 3.0, "unknown": 3.0, "residential": 1.25}.get(edges[_pair[k]].kind, 1.0)
	_astar.connect_points(a, b, false)

## Closest point on the network within `reach` metres, or {} when off the map.
func nearest(p: Vector2, reach := 40.0) -> Dictionary:
	var best := reach; var hit := {}; var r := ceili(reach / BIN); var c := Vector2i(floori(p.x / BIN), floori(p.y / BIN))
	for ring in r + 1:
		if not hit.is_empty() and best < (ring - 1) * BIN: break
		for bx in range(c.x - ring, c.x + ring + 1):
			for bz in range(c.y - ring, c.y + ring + 1):
				if maxi(absi(bx - c.x), absi(bz - c.y)) != ring: continue
				for code in _bins.get(Vector2i(bx, bz), PackedInt32Array()):
					var e := edges[code >> 10]; var i: int = code & 1023
					var q := Geometry2D.get_closest_point_to_segment(p, e.pts[i], e.pts[i + 1]); var d := q.distance_to(p)
					if d < best:
						best = d; hit = {"edge": e, "seg": i, "point": q, "dist": d, "s": e.cum[i] + q.distance_to(e.pts[i]), "dir": (e.pts[i + 1] - e.pts[i]).normalized()}
	return hit

## Points along every road the player could reach within `dist` metres of travel, given the
## current direction. Used to load cells on each branch of an upcoming junction.
func reachable(p: Vector2, dir: Vector2, dist: float, step := 40.0) -> Array:
	var out := []  # [Vector2, travel distance]
	var h := nearest(p, 60.0)
	if h.is_empty(): return out
	var e: Edge = h.edge; var forward := dir.dot(h.dir) >= 0.0
	var done := {}; var open := [[e, h.s, forward, 0.0]]
	while not open.is_empty() and out.size() < 400:
		var o: Array = open.pop_front(); var c: Edge = o[0]; var s: float = o[1]; var fw: bool = o[2]; var travelled: float = o[3]
		var left := c.length - s if fw else s; var t := 0.0
		while t < left and travelled + t < dist:
			out.append([c.at(s + t if fw else s - t), travelled + t]); t += step
		if travelled + left >= dist: continue
		var n := c.b if fw else c.a; var key := n * 2 + 1
		if done.has(key): continue
		done[key] = true
		for id in out_edges[n]:
			if id == c.id and out_edges[n].size() > 1: continue
			var ne := edges[id]; open.append([ne, 0.0 if ne.a == n else ne.length, ne.a == n, travelled + left])
	return out

func nearest_node(p: Vector2) -> int:
	var best := INF; var at := -1
	for n in _main:
		var d := p.distance_squared_to(nodes[n])
		if d < best: best = d; at = n
	return at

## Centreline through the given points, following the network, as {pts, streets, nodes, widths}.
func route(waypoints: Array, closed := false) -> Dictionary:
	var ids := PackedInt32Array(); var stops := PackedInt32Array()
	for w in waypoints: stops.append(nearest_node(w))
	if closed: stops.append(stops[0])
	for s in stops.size() - 1:
		var leg := _astar.get_id_path(stops[s], stops[s + 1])
		if leg.is_empty(): return {}
		ids.append_array(PackedInt32Array(Array(leg.slice(0 if s == 0 else 1))))
	# a waypoint that snapped to a node beside the route leaves an out-and-back spur: cut it
	var i := 0
	while i + 2 < ids.size():
		if ids[i] == ids[i + 2]: ids.remove_at(i + 2); ids.remove_at(i + 1); i = maxi(0, i - 1)
		else: i += 1
	var pts := PackedVector2Array(); var widths := PackedFloat32Array(); var streets := PackedStringArray()
	for k in ids.size() - 1:
		var e := edges[_pair[Vector2i(ids[k], ids[k + 1])]]; var q := e.pts.duplicate()
		if e.a != ids[k]: q.reverse()
		for j in q.size():
			if pts.size() and pts[-1].distance_to(q[j]) < 0.05: continue
			pts.append(q[j]); widths.append(e.width)
		if e.street and (streets.is_empty() or streets[-1] != e.street): streets.append(e.street)
	return {"pts": pts, "widths": widths, "streets": streets, "nodes": ids}

func find_street(street: String, near: Vector2) -> Dictionary:
	var best := INF; var out := {}
	for e in edges:
		if e.street != street or e.length < 30.0: continue
		var m := e.at(e.length * 0.5)
		if m.distance_to(near) < best: best = m.distance_to(near); out = {"edge": e, "s": e.length * 0.5, "point": m, "dir": e.dir_at(e.length * 0.5)}
	return out
