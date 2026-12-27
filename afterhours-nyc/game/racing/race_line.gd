class_name RaceLine
extends RefCounted
## A drivable line along a road route: resampled, eased inside the road width, with a target
## speed at every point from curvature and braking distance.

const STEP := 4.0
var pts: PackedVector2Array
var width: PackedFloat32Array
var cum: PackedFloat32Array
var speed: PackedFloat32Array
var closed := false
var length := 0.0

static func build(route: Dictionary, is_closed: bool, mu := 0.92, brake := 6.2, vmax := 58.0) -> RaceLine:
	var l := RaceLine.new(); l.closed = is_closed
	var src: PackedVector2Array = route.pts; var w: PackedFloat32Array = route.widths
	var carry := 0.0
	for i in src.size() - 1:
		var d := src[i].distance_to(src[i + 1]); var s := carry
		while s < d: l.pts.append(src[i].lerp(src[i + 1], s / d)); l.width.append(w[i]); s += STEP
		carry = s - d
	if is_closed and l.pts.size() > 2 and l.pts[0].distance_to(l.pts[-1]) < STEP * 0.6: l.pts.remove_at(l.pts.size() - 1); l.width.remove_at(l.width.size() - 1)
	var n := l.pts.size(); var home := l.pts.duplicate()
	# relax towards the shortest smooth path, held inside the road: cuts corners the way a driver would
	for it in 60:
		var q := l.pts.duplicate()
		for i in range(0 if is_closed else 1, n if is_closed else n - 1):
			var mid := (l.pts[(i - 1 + n) % n] + l.pts[(i + 1) % n]) * 0.5
			q[i] = home[i] + (l.pts[i].lerp(mid, 0.85) - home[i]).limit_length(maxf(0.4, l.width[i] * 0.5 - 1.9))
		l.pts = q
	l.speed.resize(n); l.cum.resize(n)
	for i in n: l.cum[i] = 0.0 if i == 0 else l.cum[i - 1] + l.pts[i].distance_to(l.pts[i - 1])
	l.length = l.cum[-1] + (l.pts[0].distance_to(l.pts[-1]) if is_closed else 0.0)
	for i in n:
		var a := l.pts[(i - 2 + n) % n] if is_closed else l.pts[maxi(0, i - 2)]; var b := l.pts[i]; var c := l.pts[(i + 2) % n] if is_closed else l.pts[mini(n - 1, i + 2)]
		var k := absf(4.0 * _area(a, b, c)) / maxf(0.001, a.distance_to(b) * b.distance_to(c) * c.distance_to(a))
		l.speed[i] = minf(vmax, sqrt(mu * 9.81 / maxf(k, 1e-4)))
	for pass_ in 2:
		for j in range(n - 1, -1, -1):
			var nx := (j + 1) % n
			if not is_closed and j == n - 1: continue
			l.speed[j] = minf(l.speed[j], sqrt(l.speed[nx] ** 2 + 2.0 * brake * STEP))
	return l

static func _area(a: Vector2, b: Vector2, c: Vector2) -> float: return ((b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)) * 0.5

## Index of the closest point, searching near `hint` first so a crossing cannot steal progress.
func closest(p: Vector2, hint := -1, span := 30) -> int:
	var n := pts.size(); var best := INF; var at := 0
	if hint < 0:
		for i in n:
			var d := p.distance_squared_to(pts[i])
			if d < best: best = d; at = i
		return at
	for o in range(-span / 3, span):
		var i := posmod(hint + o, n) if closed else clampi(hint + o, 0, n - 1); var d := p.distance_squared_to(pts[i])
		if d < best: best = d; at = i
	return at

func ahead(i: int, metres: float) -> int:
	var k := i + ceili(metres / STEP); return k % pts.size() if closed else mini(k, pts.size() - 1)
func dir(i: int) -> Vector2:
	var n := pts.size(); var j := (i + 1) % n if closed else mini(i + 1, n - 1); var k := i if j != i else i - 1
	return (pts[j] - pts[k]).normalized()
