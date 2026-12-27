class_name PauseMenu
extends CanvasLayer
## Pause screen and race result card.

var drive: Drive
var _shade := ColorRect.new()
var _panel: PanelContainer
var _result := false

func _ready() -> void: layer = 10; process_mode = Node.PROCESS_MODE_ALWAYS; _shade.color = Color(0, 0, 0, 0.45); _shade.set_anchors_preset(Control.PRESET_FULL_RECT); _shade.visible = false; _shade.theme = UiKit.theme(); add_child(_shade)

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("pause") and not _result:
		if _shade.visible: close()
		else: open()

func _card(width := 420.0) -> VBoxContainer:
	if _panel: _panel.queue_free()
	_panel = PanelContainer.new(); _panel.set_anchors_preset(Control.PRESET_CENTER); _panel.grow_horizontal = Control.GROW_DIRECTION_BOTH; _panel.grow_vertical = Control.GROW_DIRECTION_BOTH; _panel.custom_minimum_size.x = width; _shade.add_child(_panel); var v := VBoxContainer.new(); _panel.add_child(v); _shade.visible = true; return v

func open() -> void:
	get_tree().paused = true; var v := _card(); v.add_child(UiKit.label("Paused", 40, UiKit.TEXT, "SemiBold"))
	var b := UiKit.button("Resume", close); v.add_child(b); b.grab_focus()
	v.add_child(UiKit.button("Restart", func() -> void: Session.start(Session.area, Session.activity)))
	v.add_child(UiKit.button("Settings", _settings)); v.add_child(UiKit.button("Controls", _controls)); v.add_child(UiKit.button("Leave to garage", Session.to_menu))

func close() -> void: get_tree().paused = false; _shade.visible = false

func _settings() -> void:
	var v := _card(640); v.add_child(UiKit.label("Settings", 34, UiKit.TEXT, "SemiBold")); v.add_child(SettingsPanel.new()); var b := UiKit.button("Back", open); v.add_child(b); b.grab_focus()

const HELP := [["Menu, pause", "Esc", "Start"], ["This list", "H", "D-pad down"], ["Throttle, brake", "W S  or arrows", "RT LT"], ["Reverse", "Hold S when stopped", "Hold LT"], ["Steer", "A D  or arrows", "Left stick"], ["Handbrake", "Space", "A"], ["Shift down, up (manual)", "Q E", "LB RB"], ["Automatic or manual", "G", ""],
	["Recover car", "R", "Y"], ["Next camera", "C", "Right stick click"], ["Look back", "B", "X"], ["Lights", "L", "D-pad up"], ["Weather and time", "F4", ""], ["Traffic: off to heavy", "T", ""], ["Motion blur", "M", ""], ["MPH or KM/H", "U", ""], ["Telemetry, streaming", "F1  F2", ""], ["Hide HUD, screenshot", "F3  F12", ""]]
static func controls_table() -> GridContainer:
	var g := GridContainer.new(); g.columns = 3; g.add_theme_constant_override("h_separation", 34); g.add_theme_constant_override("v_separation", 5)
	for h in ["", "Keyboard", "Controller"]: g.add_child(UiKit.label(h, 18, UiKit.ACCENT))
	for r in HELP: g.add_child(UiKit.label(r[0], 20, UiKit.DIM)); g.add_child(UiKit.label(r[1], 20)); g.add_child(UiKit.label(r[2], 20))
	return g
func _controls() -> void:
	var v := _card(640); v.add_child(UiKit.label("Controls", 34, UiKit.TEXT, "SemiBold")); v.add_child(controls_table()); var b := UiKit.button("Back", open); v.add_child(b); b.grab_focus()

func show_result(r: Dictionary) -> void:
	_result = true; var v := _card(480); var head: String = "Finished" if r.of == 1 else ["Won", "Second", "Third", "Fourth", "Fifth", "Sixth"][r.place - 1]
	v.add_child(UiKit.label(head, 52, UiKit.ACCENT if r.place == 1 else UiKit.TEXT, "SemiBold")); v.add_child(UiKit.label(r.name, 24, UiKit.DIM)); v.add_child(UiKit.label("%s%s" % [UiKit.clock(r.time), "   new best" if r.get("best", false) else ""], 32))
	for s in r.standings:
		var h := HBoxContainer.new(); var n := UiKit.label("%d   %s" % [s[0], s[1]], 22, UiKit.TEXT if s[1] == "You" else UiKit.DIM); n.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(n); h.add_child(UiKit.label(UiKit.clock(s[2]) if s[2] >= 0.0 else "still driving", 22, UiKit.DIM)); v.add_child(h)
	v.add_child(UiKit.label("Prize  $%d" % r.prize, 24))
	var b := UiKit.button("Race again", func() -> void: Session.start(Session.area, Session.activity)); v.add_child(b); b.grab_focus()
	v.add_child(UiKit.button("Keep driving", func() -> void: Session.start(Session.area, "free"))); v.add_child(UiKit.button("Back to garage", Session.to_menu))
