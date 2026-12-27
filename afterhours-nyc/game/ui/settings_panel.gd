class_name SettingsPanel
extends VBoxContainer
## Settings rows. Every row changes something real and applies at once.

func _init() -> void:
	add_theme_constant_override("separation", 8)
	_choice("Speed units", "units", {"mph": "MPH", "kmh": "KM/H"})
	var presets := {}; var d := VehicleSpec.read_json("res://data/vehicles/handling_presets.json")
	for k in d.presets: presets[k] = d.presets[k].name
	_choice("Handling", "preset", presets)
	_choice("Graphics", "quality", {0: "Low", 1: "Medium", 2: "High"})
	_choice("Motion blur", "motion_blur", {0: "Off", 1: "Subtle", 2: "Strong"})
	_choice("Traffic", "traffic", {0: "Off", 1: "Light", 2: "Normal", 3: "Heavy"}); _choice("Pedestrians", "pedestrians", {0: "Off", 1: "Few", 2: "Normal"})
	_slider("Render scale", "render_scale", 0.5, 1.0, 0.05, "%.2f")
	_slider("Field of view, horizontal", "fov", 60, 100, 1, "%d°")
	_toggle("Widen view with speed", "dynamic_fov"); _toggle("Camera shake", "camera_shake"); _toggle("Fullscreen", "fullscreen"); _toggle("Vertical sync", "vsync")
	_slider("Stick dead zone", "dead_zone", 0.0, 0.4, 0.01, "%.2f"); _slider("Stick linearity", "linearity", 1.0, 3.0, 0.1, "%.1f")
	_slider("Master volume", "volume", 0, 1, 0.05, "%.2f"); _slider("Engine volume", "engine_volume", 0, 1, 0.05, "%.2f")

func _row(name_: String, c: Control) -> HBoxContainer:
	var h := HBoxContainer.new(); var l := UiKit.label(name_, 20, UiKit.DIM); l.custom_minimum_size.x = 260; h.add_child(l); c.size_flags_horizontal = SIZE_EXPAND_FILL; h.add_child(c); add_child(h); return h
func _choice(n: String, key: String, opts: Dictionary) -> void:
	var o := OptionButton.new(); var ks := opts.keys()
	for k in ks: o.add_item(opts[k])
	o.selected = ks.find(Settings.get_value(key)); o.item_selected.connect(func(i: int) -> void: Settings.set_value(key, ks[i])); _row(n, o)
func _toggle(n: String, key: String) -> void:
	var c := CheckButton.new(); c.button_pressed = Settings.get_value(key); c.toggled.connect(func(v: bool) -> void: Settings.set_value(key, v)); _row(n, c)
func _slider(n: String, key: String, lo: float, hi: float, step: float, fmt: String) -> void:
	var s := HSlider.new(); s.min_value = lo; s.max_value = hi; s.step = step; s.value = Settings.get_value(key); s.size_flags_vertical = SIZE_SHRINK_CENTER
	var h := _row(n, s); var v := UiKit.label(fmt % s.value, 20); v.custom_minimum_size.x = 60; h.add_child(v)
	s.value_changed.connect(func(x: float) -> void: Settings.set_value(key, x); v.text = fmt % x)
