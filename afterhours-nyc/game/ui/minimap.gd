class_name Minimap
extends Control
## Heading-up road map drawn from the road graph, with race route, gates and other cars.

var graph: RoadGraph
var car: VehicleController
var race: Race
var rivals: Array = []
var radius := 92.0
var _roads: Array = []  # [PackedVector2Array, width, centre, half extent]

func setup(g: RoadGraph, c: VehicleController) -> void:
	graph = g; car = c
	for e in g.edges:
		var r := Rect2(e.pts[0], Vector2.ZERO)
		for p in e.pts: r = r.expand(p)
		_roads.append([e.pts, maxf(e.width, 4.0) * (0.6 if e.kind == "service" else 1.0), r.get_center(), r.size.length() * 0.5, e.kind == "service"])

func _process(_dt: float) -> void: if visible: queue_redraw()

func _draw() -> void:
	if car == null: return
	var c := size * 0.5; var v := clampf(absf(car.speed) / 50.0, 0.0, 1.0); var span := lerpf(150.0, 330.0, v); var k := radius / span
	draw_circle(c, radius + 5, Color(UiKit.INK, 0.80)); draw_arc(c, radius + 5, 0, TAU, 96, UiKit.LINE, 1.5, true)
	var t := car.get_global_transform_interpolated(); var o := Vector2(t.origin.x, t.origin.z); var yaw := atan2(t.basis.z.x, t.basis.z.z)
	# world (x, z) with the car's heading pointing up the screen
	var x := Transform2D(PI + yaw, c).scaled_local(Vector2(k, k)).translated_local(-o)
	for r in _roads:
		if (r[2] as Vector2).distance_to(o) > span + r[3]: continue
		_clipped(x, r[0], maxf(1.0, r[1] * k), Color("#4b525b") if not r[4] else Color("#33383f"), c)
	if race:
		_clipped(x, race.line.pts, 3.0, Color(UiKit.ACCENT, 0.75), c, true)
		var q: Vector2 = x * (race.gates[race.entrants[0].gate % race.gates.size()][0] as Vector2) - c
		draw_circle(c + q.limit_length(radius - 3), 5.0, UiKit.ACCENT); draw_circle(c + q.limit_length(radius - 3), 2.5, UiKit.INK)
	for r: VehicleController in rivals:
		var q: Vector2 = x * Vector2(r.global_position.x, r.global_position.z) - c
		if q.length() < radius: draw_circle(c + q, 4.0, UiKit.TEXT)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -9), c + Vector2(6, 7), c + Vector2(0, 3.5), c + Vector2(-6, 7)]), UiKit.ACCENT)
	var n := Vector2(0, -1).rotated(PI + yaw) * (radius + 5); draw_circle(c + n, 9, UiKit.PANEL); draw_string(UiKit.font("SemiBold"), c + n + Vector2(-4, 5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiKit.TEXT)

func _clipped(x: Transform2D, pts: PackedVector2Array, w: float, col: Color, c: Vector2, loop := false) -> void:
	var a: Vector2 = x * pts[0]
	for i in range(1, pts.size() + (1 if loop and race.line.closed else 0)):
		var b: Vector2 = x * pts[i % pts.size()]; var h := Geometry2D.segment_intersects_circle(a, b, c, radius); var inside_a := a.distance_to(c) <= radius; var inside_b := b.distance_to(c) <= radius
		if inside_a and inside_b: draw_line(a, b, col, w, true)
		elif inside_a or inside_b or h >= 0.0:
			var p := a if inside_a else a.lerp(b, maxf(h, 0.0)); var back := Geometry2D.segment_intersects_circle(b, a, c, radius); var q := b if inside_b else b.lerp(a, maxf(back, 0.0))
			draw_line(p, q, col, w, true)
		a = b
