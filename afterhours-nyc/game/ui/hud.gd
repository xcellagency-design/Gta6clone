class_name Hud
extends CanvasLayer
## Driving display: speed, revs, gear, map, street, race state, notices, telemetry, streaming.

var car: VehicleController
var streamer: WorldStreamer
var minimap := Minimap.new()
var dial := Control.new()
var root := Control.new()
var _street := UiKit.label("", 24); var _note := UiKit.label("", 24); var _note_t := 0.0
var _center := UiKit.label("", 120, UiKit.TEXT, "SemiBold"); var _race_l := UiKit.label("", 30); var _race_big := UiKit.label("", 58, UiKit.TEXT, "SemiBold"); var _race_time := UiKit.label("", 30)
var _tele := Label.new(); var _stream := Label.new(); var _wrong := UiKit.label("WRONG WAY", 44, UiKit.ALERT, "SemiBold")
var _street_timer := 0.0
var _go_t := 0.0
var help_card := PanelContainer.new()
var _hint := UiKit.label("Esc  menu      H  controls", 20)
var _hint_t := 14.0
var _trace: Array = []

func setup(c: VehicleController, s: WorldStreamer) -> void:
	car = c; streamer = s; layer = 5
	root.set_anchors_preset(Control.PRESET_FULL_RECT); root.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.theme = UiKit.theme(); add_child(root)
	dial.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT); dial.offset_left = -330; dial.offset_top = -310; dial.offset_right = -30; dial.offset_bottom = -26; dial.draw.connect(_draw_dial); root.add_child(dial)
	minimap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT); minimap.offset_left = 34; minimap.offset_top = -270; minimap.offset_right = 244; minimap.offset_bottom = -60; root.add_child(minimap); minimap.setup(s.graph, c)
	_street.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT); _street.offset_left = 40; _street.offset_top = -50; _street.offset_bottom = -18; root.add_child(_street)
	_place(_note, 0.5, 0.80); _place(_center, 0.5, 0.26); _place(_wrong, 0.5, 0.20); _wrong.visible = false
	var tl := VBoxContainer.new(); tl.position = Vector2(40, 30); tl.add_theme_constant_override("separation", -4); root.add_child(tl); tl.add_child(_race_big); tl.add_child(_race_l); tl.add_child(_race_time)
	for l: Label in [_tele, _stream]:
		l.add_theme_font_override("font", ThemeDB.fallback_font); l.add_theme_font_size_override("font_size", 14); l.add_theme_stylebox_override("normal", UiKit.box(Color(UiKit.INK, 0.82), UiKit.LINE, 14)); l.visible = false; root.add_child(l)
	_tele.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT); _tele.offset_left = -440; _tele.offset_right = -24; _tele.offset_top = 24
	_stream.position = Vector2(40, 190)
	for l: Label in [_street, _note, _center, _race_big, _race_l, _race_time, _wrong]: l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7)); l.add_theme_constant_override("shadow_offset_y", 2); l.add_theme_constant_override("shadow_offset_x", 0)
	help_card.set_anchors_preset(Control.PRESET_CENTER); help_card.grow_horizontal = Control.GROW_DIRECTION_BOTH; help_card.grow_vertical = Control.GROW_DIRECTION_BOTH; help_card.mouse_filter = Control.MOUSE_FILTER_IGNORE; help_card.visible = false; help_card.theme = UiKit.theme(); add_child(help_card)
	var hv := VBoxContainer.new(); help_card.add_child(hv); hv.add_child(UiKit.label("Controls", 30, UiKit.TEXT, "SemiBold")); hv.add_child(PauseMenu.controls_table()); hv.add_child(UiKit.label("H closes this list. The game keeps running.", 18, UiKit.DIM))
	_place(_hint, 0.5, 0.955); _hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8)); _hint.add_theme_constant_override("shadow_offset_y", 2)
	Events.notify.connect(func(t: String, sec: float) -> void: _note.text = t; _note_t = sec)
	Events.race_state_changed.connect(_on_race)

func _place(l: Label, ax: float, ay: float) -> void:
	l.anchor_left = ax; l.anchor_right = ax; l.anchor_top = ay; l.anchor_bottom = ay; l.grow_horizontal = Control.GROW_DIRECTION_BOTH; l.grow_vertical = Control.GROW_DIRECTION_BOTH; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; root.add_child(l)

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("help"): help_card.visible = not help_card.visible; _hint_t = 0.0
	elif e.is_action_pressed("telemetry"): _tele.visible = not _tele.visible
	elif e.is_action_pressed("debug_stream"): _stream.visible = not _stream.visible
	elif e.is_action_pressed("hide_hud"): root.visible = not root.visible
	elif e.is_action_pressed("toggle_units"): Settings.set_value("units", "kmh" if Settings.get_value("units") == "mph" else "mph")
func show_telemetry(on: bool) -> void: _tele.visible = on
func show_streaming(on: bool) -> void: _stream.visible = on

func _process(dt: float) -> void:
	if car == null: return
	dial.queue_redraw(); _hint_t -= dt; _hint.modulate.a = clampf(_hint_t, 0.0, 1.0); _note_t -= dt; _note.modulate.a = clampf(_note_t * 3.0, 0.0, 1.0); _go_t -= dt
	_street_timer -= dt
	if _street_timer <= 0.0:
		_street_timer = 0.25; var h := streamer.graph.nearest(Vector2(car.global_position.x, car.global_position.z), 30.0); var n: String = h.edge.street if h else ""
		if n and n != _street.text: _street.text = n; Events.street_changed.emit(n)
	if _tele.visible: _tele.text = telemetry()
	if _stream.visible: _stream.text = streaming()

func _on_race(s: Dictionary) -> void:
	if s.is_empty(): return
	_race_big.text = "%d/%d" % [s.place, s.of] if s.of > 1 else ""; _race_big.visible = s.of > 1
	_race_l.text = ("LAP %d/%d   " % [s.lap, s.laps] if s.laps > 1 else "") + "GATE %d/%d" % [s.gate, s.gates]; _race_time.text = UiKit.clock(s.clock)
	if s.state == Race.GRID: _center.text = str(clampi(ceili(s.countdown), 1, 3)); _go_t = 0.9
	else: _center.text = "GO" if _go_t > 0.0 else ""
	_wrong.visible = s.wrong_way

func _draw_dial() -> void:
	var d := car.drive; var c := Vector2(150, 150); var r := 118.0; var a0 := deg_to_rad(140.0); var a1 := deg_to_rad(370.0)
	var maxr: float = ceilf(car.spec.engine.limiter_rpm / 1000.0) * 1000.0; var red: float = car.spec.engine.redline_rpm; var rpm := clampf(d.rpm(), 0.0, maxr); var ang := func(x: float) -> float: return lerpf(a0, a1, x / maxr)
	dial.draw_circle(c, r + 22, Color(UiKit.INK, 0.62))
	dial.draw_arc(c, r, a0, a1, 80, Color(UiKit.TEXT, 0.16), 9.0, true)
	dial.draw_arc(c, r, ang.call(red), a1, 16, Color(UiKit.ALERT, 0.65), 9.0, true)
	dial.draw_arc(c, r, a0, ang.call(rpm), 80, UiKit.ALERT if rpm > red * 0.97 else UiKit.TEXT, 9.0, true)
	var f := UiKit.font("Medium"); var fb := UiKit.font("SemiBold")
	for i in int(maxr / 1000.0) + 1:
		var a: float = ang.call(i * 1000.0); var u := Vector2(cos(a), sin(a)); dial.draw_line(c + u * (r - 11), c + u * (r - 19), Color(UiKit.TEXT, 0.5), 1.5, true); _mid(f, c + u * (r - 30) + Vector2(0, 5), str(i), 15, UiKit.DIM)
	_mid(fb, c + Vector2(0, 22), str(Settings.speed_text(car.speed)), 82, UiKit.TEXT); _mid(f, c + Vector2(0, 44), Settings.speed_unit(), 19, UiKit.DIM)
	_mid(fb, c + Vector2(0, 92), "R" if d.gear < 0 else "N" if d.gear == 0 else str(d.gear), 44, UiKit.ACCENT); _mid(f, c + Vector2(0, 112), "AUTO" if d.auto else "MANUAL", 14, UiKit.DIM)
	var x := 62.0
	for q in [["ABS", car.abs_active], ["TC", car.tc_active], ["HB", car.handbrake > 0.1]]:
		dial.draw_string(f, Vector2(x, 284), q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UiKit.ACCENT if q[1] else Color(UiKit.DIM, 0.45)); x += 72
	if car.spec.engine.get("turbo", {}).get("gain", 0.0) > 0.0: dial.draw_arc(c, r - 44, a0, lerpf(a0, a1, d.boost), 40, Color(UiKit.ACCENT, 0.8), 3.0, true)

func _mid(f: Font, p: Vector2, t: String, s: int, col: Color) -> void: dial.draw_string(f, p - Vector2(f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x * 0.5, 0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, s, col)

func telemetry() -> String:
	var t := "speed %6.1f km/h  lateral %5.1f m/s\naccel  long %5.2f g   lat %5.2f g\nrpm %5d  gear %d  torque %5.0f Nm  boost %.2f\nthrottle %.2f  brake %.2f  steer %+.2f (%.1f°)\n" % [car.speed * 3.6, car.lateral_speed, car.accel_local.z / 9.81, car.accel_local.x / -9.81, car.drive.rpm(), car.drive.gear, car.drive.engine_torque, car.drive.boost, car.throttle, car.brake, car.steer, rad_to_deg(car.steer_angle)]
	for i in 4: var w := car.wheels[i]; t += "%s load %5.0f N  slip %+.2f  angle %+5.1f°  use %3d%%  %s\n" % [["FL", "FR", "RL", "RR"][i], w.load_n, w.slip, rad_to_deg(atan(w.angle)), w.rho * 100.0, w.surface if w.contact else "air"]
	return t + "%d fps   frame %.1f ms   physics %.2f ms\ndraws %d   prims %dk   vram %d MB" % [Engine.get_frames_per_second(), 1000.0 / maxf(1.0, Engine.get_frames_per_second()), Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0]

func streaming() -> String:
	var s := streamer.stats
	return "STREAMING  %s  cell %d m\nready %d  queued %d  loading %d  building %d\nloaded/unloaded total %d / %d\nlatency p50 %.0f ms  p95 %.0f ms\nneeds %.0f m ahead   nearest without collision %.0f m\nbuild this frame %.2f ms  (budget %.1f)\nworst step %.2f ms  %s\ncell data %.1f MB   static memory %.0f MB\nticks on fallback ground %d" % [streamer.area, streamer.cell_size, s.loaded, s.queued, s.loading, s.building, s.loaded_total, s.unloaded_total, s.p50_ms, s.p95_ms, s.required_m, s.nearest_missing_m, s.step_ms, streamer.budget_ms, s.worst_step_ms, s.worst_step, s.bytes / 1048576.0, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, s.fallback_ticks]
