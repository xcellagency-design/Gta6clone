class_name LaneNet
extends RefCounted
## Lanes, turns and right of way, derived from the road graph. A "leg" is what one car drives next:
## the turn out of the previous street plus the lane up to the next stop line. Positions are
## Vector2(x, z), right of a direction d is (-d.y, d.x), as in RoadGraph.

const RANK := {"trunk": 4, "primary": 4, "secondary": 3, "tertiary": 2, "residential": 1, "unclassified": 1, "living_street": 0}
enum { NONE, STOP, SIGNAL }

class Leg:
	var edge: RoadGraph.Edge
	var forward := true
	var lane := 0
	var node := -1         # junction at the far end
	var from_node := -1
	var pts: PackedVector2Array
	var cum: PackedFloat32Array
	var limit: PackedFloat32Array  # speed allowed by curvature and the street at each point
	var length := 0.0
	var turn := 0          # -1 left, 0 straight, 1 right, for the turn at its start
	var turn_len := 0.0    # length of that turn; the car is inside the junction until then
	var control := NONE    # what the car meets at the far end
	var group := 0         # signal group of that approach

	func index(s: float) -> int: return clampi(cum.bsearch(s) - 1, 0, pts.size() - 2)
	func at(s: float) -> Vector2:
		var i := index(s); var d := cum[i + 1] - cum[i]; return pts[i].lerp(pts[i + 1], clampf((s - cum[i]) / d, 0.0, 1.0) if d > 0.001 else 0.0)
	func dir(s: float) -> Vector2: var i := index(s); return (pts[i + 1] - pts[i]).normalized()

var graph: RoadGraph
var bounds: Rect2
var usable: PackedInt32Array   # edge id * 2, plus 1 when driven from a to b: where traffic may start
var _ok := {}                  # the same codes -> true, for every way that leads somewhere
var half: PackedFloat32Array   # half width of the widest street at each node
var ways: PackedInt32Array     # number of streets meeting at each node

func setup(g: RoadGraph, playable: Rect2) -> void:
	graph = g; bounds = playable; half.resize(g.nodes.size()); ways.resize(g.nodes.size())
	for e in g.edges:
		if not RANK.has(e.kind): continue
		_ok[e.id * 2 + 1] = true
		if not e.oneway: _ok[e.id * 2] = true
		for n in [e.a, e.b]: half[n] = maxf(half[n], e.width * 0.5); ways[n] += 1
	# take out ways that end in a cul-de-sac inside the map, then ways that only lead to those
	var again := true
	while again:
		again = false
		for code: int in _ok.keys():
			var e := g.edges[code >> 1]; var n := e.b if code & 1 else e.a
			if bounds.has_point(g.nodes[n]) and _onward(e, n).is_empty(): _ok.erase(code); again = true
	for code: int in _ok:
		var e := g.edges[code >> 1]
		if e.length > 12.0 and bounds.has_point(e.at(e.length * 0.5)): usable.append(code)

func _onward(from: RoadGraph.Edge, n: int) -> Array:
	var out := []; var d0 := from.dir_at(from.length) if from.b == n else -from.dir_at(0.0)
	for id in graph.out_edges[n]:
		var e: RoadGraph.Edge = graph.edges[id]; var fw := e.a == n
		if (e == from and e.a != e.b) or not _ok.has(id * 2 + int(fw)): continue
		var a := rad_to_deg(d0.angle_to(e.dir_at(0.0) if fw else -e.dir_at(e.length)))
		if absf(a) < 150.0: out.append([e, fw, 0 if absf(a) < 38.0 else 1 if a > 0.0 else -1])
	return out

func allowed(id: int, forward: bool) -> bool: return _ok.has(id * 2 + int(forward))
static func lanes_per_way(e: RoadGraph.Edge) -> int: return e.lanes if e.oneway else maxi(1, e.lanes / 2)

## Distance of a lane's centre to the right of the street's centreline, matching the painted lines.
static func lane_offset(e: RoadGraph.Edge, lane: int) -> float:
	if e.oneway:
		if e.lanes <= 1 or e.kind == "residential": return 0.0
		return -e.width * 0.5 + 0.6 + (lane + 0.5) * (e.width - 1.2) / e.lanes
	if e.lanes >= 4: return 1.9 + 3.55 * lane
	return {"secondary": 1.95, "tertiary": 1.8}.get(e.kind, 1.3)

## Where a car stops before a node: behind the painted line at controlled junctions.
func setback(e: RoadGraph.Edge, node: int, control: int) -> float:
	if ways[node] < 3: return 0.6
	return minf(half[node] + 2.2 + ([1.0, 1.7, 5.7][control] as float), e.length * 0.42)

func control_at(e: RoadGraph.Edge, node: int) -> int: return e.control_b if node == e.b else e.control_a

## Streets a car on `leg` may take next: no U-turns, and turns only from the lane that allows them.
func exits(leg: Leg) -> Array:
	var all := _onward(leg.edge, leg.node); var per := lanes_per_way(leg.edge)
	if per < 2 or all.size() < 2: return all
	var fit := all.filter(func(x): return x[2] == 0 or (x[2] == 1 and leg.lane == per - 1) or (x[2] == -1 and leg.lane == 0))
	return fit if fit else all

## Build the leg along `e`, joined to the end of `prev` by a smooth turn.
func leg(e: RoadGraph.Edge, forward: bool, lane: int, prev: Leg = null, turn := 0) -> Leg:
	var l := Leg.new(); l.edge = e; l.forward = forward; l.turn = turn; l.node = e.b if forward else e.a; l.from_node = e.a if forward else e.b
	l.lane = clampi(lane, 0, lanes_per_way(e) - 1); l.control = control_at(e, l.node)
	var cut0 := setback(e, l.from_node, NONE); var cut1 := setback(e, l.node, l.control)
	if cut0 + cut1 > e.length - 1.0: var k := maxf(0.2, e.length - 1.0) / (cut0 + cut1); cut0 *= k; cut1 *= k
	var off := lane_offset(e, l.lane); var line := PackedVector2Array(); var s := cut0; var end := e.length - cut1
	while true:
		var q := s if forward else e.length - s; var d := _smooth_dir(e, q) * (1.0 if forward else -1.0); line.append(e.at(q) + Vector2(-d.y, d.x) * off)
		if s >= end: break
		s = minf(end, s + 6.0)
	var pts := PackedVector2Array()
	if prev:
		var p0 := prev.pts[-1]; var d0 := prev.dir(prev.length); var p3 := line[0]; var d3 := (line[1] - line[0]).normalized(); var gap := p0.distance_to(p3); var h := gap * (0.36 if turn == 0 else 0.42)
		if gap > 0.3:
			var n := clampi(ceili(gap / 1.6), 2, 14)
			for i in n: pts.append(p0.bezier_interpolate(p0 + d0 * h, p3 - d3 * h, p3, float(i) / n))
	var start := pts.size(); pts.append_array(line); l.pts = pts
	l.cum.append(0.0)
	for i in range(1, pts.size()): l.cum.append(l.cum[-1] + maxf(0.001, pts[i].distance_to(pts[i - 1])))
	l.length = l.cum[-1]; l.turn_len = l.cum[start]; l.limit.resize(pts.size())
	for i in pts.size():
		var a := pts[maxi(0, i - 1)]; var b := pts[i]; var c := pts[mini(pts.size() - 1, i + 1)]; var bend := absf((b - a).angle_to(c - b)); var run := maxf(0.5, (a.distance_to(b) + b.distance_to(c)) * 0.5)
		l.limit[i] = minf(e.mph * 0.447, sqrt(2.4 / maxf(bend / run, 0.0005)))
	var t := (pts[-1] - pts[-2]).normalized(); l.group = 0 if absf(t.y) >= absf(t.x) else 1
	return l

static func _smooth_dir(e: RoadGraph.Edge, s: float) -> Vector2: return (e.at(minf(e.length, s + 1.5)) - e.at(maxf(0.0, s - 1.5))).normalized()

## Signal state for an approach: 0 red, 1 amber, 2 green. Same timing as signal.gdshader.
static func signal_state(node: int, group: int, clock: float) -> int:
	var t := fmod(clock + (node % 32) * 3.7 + group * 28.0, 56.0); return 2 if t < 23.0 else 1 if t < 26.5 else 0

## Do two paths through the same junction come within a car's width of each other?
static func conflict(a: Leg, b: Leg) -> bool:
	if a == b: return false
	var i := 0
	while i < a.pts.size() - 1 and a.cum[i] < a.turn_len + 3.0:
		var j := 0
		while j < b.pts.size() - 1 and b.cum[j] < b.turn_len + 3.0:
			if a.pts[i].distance_squared_to(b.pts[j]) < 5.5: return true
			j += 1
		i += 1
	return false
