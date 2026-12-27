class_name Race
extends Node3D
## One race: route, gates, grid, countdown, laps, standings and result.

enum { GRID, RUNNING, FINISHED }
class Entrant:
	var car: VehicleController
	var name := ""
	var ai: AiDriver
	var gate := 0  # next gate to take
	var lap := 0
	var index := 0
	var progress := 0.0
	var finish_time := -1.0
	var place := 1

signal finished(result: Dictionary)
var def := {}
var line: RaceLine
var streets: PackedStringArray
var gates: Array = []  # [pos, dir, half width, line index]
var entrants: Array[Entrant] = []
var state := GRID
var clock := 0.0
var countdown := 3.99
var laps := 1
var visuals := true
var height: Callable
var _posts: Array[Node3D] = []
var _mat_next := StandardMaterial3D.new()
var _mat_after := StandardMaterial3D.new()
var _sound: AudioStreamPlayer
var _beeped := 4
var _shown := -1

func setup(d: Dictionary, graph: RoadGraph, ground: Callable, with_visuals := true) -> bool:
	def = d; height = ground; visuals = with_visuals; laps = int(d.get("laps", 1)); var closed: bool = d.type == "circuit"
	var way := []
	for w in d.route: way.append(Vector2(w[0], w[1]))
	var r := graph.route(way, closed)
	if r.is_empty() or r.pts.size() < 4: push_error("race %s: no route" % d.id); return false
	streets = r.streets; line = RaceLine.build(r, closed)
	var spacing: float = d.get("gate_spacing", 170.0); var n := maxi(3, roundi(line.length / spacing)); var stride := float(line.pts.size()) / n
	for i in range(1, n + 1):
		var at := int(i * stride) % line.pts.size() if closed else mini(int(i * stride), line.pts.size() - 6)
		var best := at
		if i < n: # keep gates out of the middle of a corner: slide to the fastest point close by
			for o in range(-9, 10):
				var c := posmod(at + o, line.pts.size()) if closed else clampi(at + o, 0, line.pts.size() - 6)
				if line.speed[c] > line.speed[best] + 0.5: best = c
			at = best
		gates.append([line.pts[at], line.dir(at), maxf(7.0, line.width[at] * 0.5 + 2.0), at])
	if visuals: _build_visuals()
	return true

## Slot 0 is pole. Cars stand behind the start line in two columns.
func grid_slot(i: int) -> Transform3D:
	var back := 7.0 + 7.5 * i; var k := int(back / RaceLine.STEP); var n := line.pts.size()
	var at := posmod(-k, n) if line.closed else maxi(0, 14 - k); var d := line.dir(at)
	var p := line.pts[at] + Vector2(-d.y, d.x) * (1.7 if i % 2 else -1.7)
	return Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)), Vector3(p.x, height.call(p.x, p.y) + 0.05, p.y))

func add_entrant(car: VehicleController, who: String, skill := -1.0) -> Entrant:
	var e := Entrant.new(); e.car = car; e.name = who; e.index = line.closest(Vector2(car.global_position.x, car.global_position.z))
	if skill > 0.0:
		e.ai = AiDriver.new(); e.ai.car = car; e.ai.line = line; e.ai.index = e.index; e.ai.skill = skill; var d := line.dir(e.index); e.ai.lane = (Vector2(car.global_position.x, car.global_position.z) - line.pts[e.index]).dot(Vector2(-d.y, d.x)); add_child(e.ai)
	entrants.append(e); car.input_enabled = false
	var all := []; for q in entrants: all.append(q.car)
	for q in entrants: if q.ai: q.ai.others = all
	return e

func _physics_process(dt: float) -> void:
	if state == GRID:
		countdown -= dt; var s := ceili(countdown)
		if s < _beeped and s > 0: _beeped = s; _beep("beep")
		if countdown <= 0.0:
			state = RUNNING; _beep("go")
			for e in entrants:
				e.car.input_enabled = true
				if e.ai: e.ai.active = true
	elif state == RUNNING or state == FINISHED: clock += dt
	for e in entrants: _track(e)
	_rank()
	Events.race_state_changed.emit(snapshot())

func _track(e: Entrant) -> void:
	var p := Vector2(e.car.global_position.x, e.car.global_position.z); e.index = line.closest(p, e.index)
	if e.finish_time >= 0.0 or state == GRID: return
	var g: Array = gates[e.gate]; var rel: Vector2 = p - g[0]; var along: float = rel.dot(g[1]); var side := absf(rel.dot(Vector2(-g[1].y, g[1].x)))
	if along > 0.0 and along < 14.0 and side < g[2] + 4.0:
		e.gate += 1
		if e == entrants[0]: _beep("gate")
		if e.gate >= gates.size():
			e.gate = 0; e.lap += 1
			if e.lap >= laps: _finish(e)
		if e == entrants[0]: _show_gates()
	var gate_i: int = gates[e.gate][3] if e.gate < gates.size() else 0; var dist: float = (gates[e.gate][0] as Vector2).distance_to(p)
	e.progress = e.lap * gates.size() + e.gate - clampf(dist / 400.0, 0.0, 0.99) + (0.0 * gate_i)

func _finish(e: Entrant) -> void:
	e.finish_time = clock; e.progress = 1e6 - clock
	if e.ai: e.ai.skill *= 0.55
	if e != entrants[0]: return
	state = FINISHED; _rank()
	var prize := int((def.get("prize", [0, 0, 0]) as Array).get(e.place - 1)) if e.place <= def.get("prize", []).size() else 0
	finished.emit({"race": def.id, "name": def.name, "time": e.finish_time, "place": e.place, "of": entrants.size(), "prize": prize, "standings": standings()})

func _rank() -> void:
	var o := entrants.duplicate(); o.sort_custom(func(a: Entrant, b: Entrant) -> bool: return a.progress > b.progress)
	for i in o.size(): o[i].place = i + 1

func standings() -> Array:
	var o := entrants.duplicate(); o.sort_custom(func(a: Entrant, b: Entrant) -> bool: return a.place < b.place)
	return o.map(func(e: Entrant) -> Array: return [e.place, e.name, e.finish_time])

func snapshot() -> Dictionary:
	var me := entrants[0] if entrants.size() else null
	if me == null: return {}
	return {"state": state, "clock": clock, "countdown": countdown, "place": me.place, "of": entrants.size(), "lap": mini(me.lap + 1, laps), "laps": laps, "gate": me.gate, "gates": gates.size(), "target": gates[me.gate % gates.size()][0], "wrong_way": _wrong_way(me)}

func _wrong_way(e: Entrant) -> bool:
	if state != RUNNING or e.car.speed < 6.0: return false
	var f := e.car.global_transform.basis.z; return Vector2(f.x, f.z).dot(line.dir(e.index)) < -0.5

func retire_to_track(e: Entrant) -> void:
	var d := line.dir(e.index); var p := line.pts[e.index]; e.car.place(Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)), Vector3(p.x, height.call(p.x, p.y) + 0.1, p.y)))

func _beep(n: String) -> void:
	if not visuals: return
	if _sound == null: _sound = AudioStreamPlayer.new(); add_child(_sound)
	_sound.stream = VehicleAudio.stream(n); _sound.play()

func _build_visuals() -> void:
	for m: StandardMaterial3D in [_mat_next, _mat_after]:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_next.albedo_color = Color(1.0, 0.62, 0.22, 0.85); _mat_after.albedo_color = Color(0.85, 0.86, 0.84, 0.28)
	for g in gates:
		var n := Node3D.new(); var y: float = height.call(g[0].x, g[0].y); n.position = Vector3(g[0].x, y, g[0].y); n.rotation.y = atan2(g[1].x, g[1].y)
		for s in [-1.0, 1.0]:
			var b := MeshInstance3D.new(); var q := BoxMesh.new(); q.size = Vector3(0.10, 3.4, 0.10); b.mesh = q; b.position = Vector3(s * g[2], 1.7, 0); b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.add_child(b)
			for i in 3: # chevrons on the road edge pointing the way through
				var c := MeshInstance3D.new(); var pm := PrismMesh.new(); pm.size = Vector3(0.9, 0.7, 0.03); c.mesh = pm; c.rotation = Vector3(-PI / 2, PI, 0); c.position = Vector3(s * (g[2] - 1.0), 0.16, -1.6 + i * 1.3); c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.add_child(c)
		add_child(n); _posts.append(n)
	_show_gates()

func _show_gates() -> void:
	if not visuals or entrants.is_empty() and _shown >= 0: return
	var k := entrants[0].gate if entrants.size() else 0; _shown = k; var last := entrants.size() > 0 and entrants[0].lap >= laps - 1
	for i in _posts.size():
		var rel := posmod(i - k, _posts.size()); var on := rel < 2 and not (last and i < k) and not (entrants.size() > 0 and entrants[0].finish_time >= 0.0)
		_posts[i].visible = on
		for c in _posts[i].get_children(): (c as MeshInstance3D).material_override = _mat_next if rel == 0 else _mat_after
