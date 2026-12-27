extends Node
## Player settings and input bindings. Persisted to user://settings.json.

signal changed(key: String)
const PATH := "user://settings.json"
const DEFAULTS := {"units": "mph", "quality": 1, "fov": 75.0, "fov_boost": 17.0, "dynamic_fov": true, "camera_shake": true, "motion_blur": 1, "traffic": 2, "pedestrians": 2, "dead_zone": 0.08, "linearity": 1.6, "volume": 0.8, "engine_volume": 0.8, "preset": "street", "render_scale": 1.0, "fullscreen": false, "vsync": true}
## action -> [physical keys], [joypad buttons], [axis, sign]
const ACTIONS := {
	"throttle": [[KEY_W, KEY_UP], [], [JOY_AXIS_TRIGGER_RIGHT, 1.0]], "brake": [[KEY_S, KEY_DOWN], [], [JOY_AXIS_TRIGGER_LEFT, 1.0]],
	"steer_left": [[KEY_A, KEY_LEFT], [], [JOY_AXIS_LEFT_X, -1.0]], "steer_right": [[KEY_D, KEY_RIGHT], [], [JOY_AXIS_LEFT_X, 1.0]],
	"handbrake": [[KEY_SPACE], [JOY_BUTTON_A], []], "shift_up": [[KEY_E], [JOY_BUTTON_RIGHT_SHOULDER], []], "shift_down": [[KEY_Q], [JOY_BUTTON_LEFT_SHOULDER], []],
	"reset_car": [[KEY_R], [JOY_BUTTON_Y], []], "camera_next": [[KEY_C], [JOY_BUTTON_RIGHT_STICK], []], "look_back": [[KEY_B], [JOY_BUTTON_X], []],
	"toggle_gearbox": [[KEY_G], [], []], "telemetry": [[KEY_F1], [], []], "debug_stream": [[KEY_F2], [], []], "toggle_units": [[KEY_U], [], []],
	"toggle_lights": [[KEY_L], [JOY_BUTTON_DPAD_UP], []], "cycle_weather": [[KEY_F4], [], []], "hide_hud": [[KEY_F3], [], []], "screenshot": [[KEY_F12], [], []], "pause": [[KEY_ESCAPE], [JOY_BUTTON_START], []],
	"help": [[KEY_H], [JOY_BUTTON_DPAD_DOWN], []], "cycle_blur": [[KEY_M], [], []], "cycle_traffic": [[KEY_T], [], []]}
var _v := DEFAULTS.duplicate()
var persist := true

func _init() -> void: _bind()

func _ready() -> void:
	persist = DisplayServer.get_name() != "headless"
	if persist: load_file()
	apply_window()

func _bind() -> void:
	for a in ACTIONS:
		if not InputMap.has_action(a): InputMap.add_action(a, 0.05)
		for k in ACTIONS[a][0]: var e := InputEventKey.new(); e.physical_keycode = k; InputMap.action_add_event(a, e)
		for b in ACTIONS[a][1]: var e := InputEventJoypadButton.new(); e.button_index = b; e.device = -1; InputMap.action_add_event(a, e)
		if ACTIONS[a][2].size(): var e := InputEventJoypadMotion.new(); e.axis = ACTIONS[a][2][0]; e.axis_value = ACTIONS[a][2][1]; e.device = -1; InputMap.action_add_event(a, e)

func get_value(k: String) -> Variant: return _v.get(k, DEFAULTS.get(k))
func set_value(k: String, v: Variant) -> void:
	if not DEFAULTS.has(k) or _v[k] == v: return
	_v[k] = v; changed.emit(k)
	if k in ["volume", "fullscreen", "vsync", "render_scale"]: apply_window()
	if persist: save_file()

## Unknown keys and wrong types in the file are ignored, so an old or edited file cannot break start-up.
func load_file(path := PATH) -> void:
	if not FileAccess.file_exists(path): return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary: return
	for k in d:
		if not DEFAULTS.has(k): continue
		if DEFAULTS[k] is int and d[k] is float: _v[k] = int(d[k])
		elif typeof(d[k]) == typeof(DEFAULTS[k]): _v[k] = d[k]
	for k in ["quality", "motion_blur", "pedestrians"]: _v[k] = clampi(_v[k], 0, 2)
	_v.traffic = clampi(_v.traffic, 0, 3); _v.fov = clampf(_v.fov, 60.0, 100.0)

func save_file(path := PATH) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(_v, " "))

func apply_window() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, _v.volume)))
	if DisplayServer.get_name() == "headless": return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if _v.vsync else DisplayServer.VSYNC_DISABLED)
	var fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if fs != _v.fullscreen: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if _v.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	get_tree().root.scaling_3d_scale = clampf(_v.render_scale, 0.5, 1.0)

func speed_text(mps: float) -> int: return roundi(absf(mps) * (2.236936 if _v.units == "mph" else 3.6))
func speed_unit() -> String: return "MPH" if _v.units == "mph" else "KM/H"
