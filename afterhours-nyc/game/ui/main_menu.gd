class_name MainMenu
extends Node3D
## Front end. The car stands in the garage behind every page, so paint and wheels show live.

var car: VehicleController
var visual: VehicleVisual
var cam := Camera3D.new()
var layer := CanvasLayer.new()
var page: VBoxContainer
var side: VBoxContainer
var _yaw := 0.62
var _spin := true

func _ready() -> void:
	RenderingServer.global_shader_parameter_set("night", 1.0); RenderingServer.global_shader_parameter_set("wetness", 0.0); RenderingServer.global_shader_parameter_set("rain", 0.0)
	_room(); _show_car()
	cam.fov = 34.0; cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(cam); cam.current = true
	add_child(layer); var r := Control.new(); r.set_anchors_preset(Control.PRESET_FULL_RECT); r.theme = UiKit.theme(); r.mouse_filter = Control.MOUSE_FILTER_IGNORE; layer.add_child(r)
	var shade := TextureRect.new(); var g := Gradient.new(); g.set_color(0, Color(0.03, 0.035, 0.04, 0.92)); g.set_color(1, Color(0.03, 0.035, 0.04, 0.0)); var gt := GradientTexture2D.new(); gt.gradient = g; shade.texture = gt; shade.set_anchors_preset(Control.PRESET_LEFT_WIDE); shade.offset_right = 900; shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; shade.mouse_filter = Control.MOUSE_FILTER_IGNORE; r.add_child(shade)
	var m := MarginContainer.new(); m.set_anchors_preset(Control.PRESET_LEFT_WIDE); m.offset_right = 640; m.offset_left = 70; m.offset_top = 56; m.offset_bottom = -40; r.add_child(m)
	side = VBoxContainer.new(); m.add_child(side); side.add_child(UiKit.label("AFTERHOURS", 66, UiKit.TEXT, "SemiBold")); var sub := UiKit.label("New York City", 26, UiKit.ACCENT); side.add_child(sub)
	var gap := Control.new(); gap.custom_minimum_size.y = 24; side.add_child(gap)
	var sc := ScrollContainer.new(); sc.size_flags_vertical = Control.SIZE_EXPAND_FILL; sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; side.add_child(sc); page = VBoxContainer.new(); page.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sc.add_child(page)
	var ver := UiKit.label("Prototype %s\nMap data © OpenStreetMap contributors,\nOverture Maps Foundation" % ProjectSettings.get_setting("application/config/version"), 16, UiKit.DIM); side.add_child(ver)
	home()

func _show_car() -> void:
	if car: car.free()
	car = VehicleController.new(); car.freeze = true; car.configure(Session.store.spec(), VehicleSpec.load_preset("street")); add_child(car); car.set_physics_process(false)
	visual = VehicleVisual.new(); car.add_child(visual); visual.setup(car, Session.store.car().look, true); visual.set_lights(false)

func _room() -> void:
	var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color("#0b0c0f"); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color("#b9b4aa"); e.ambient_light_energy = 0.42; e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY; e.sky = _studio(); e.adjustment_enabled = true; e.adjustment_saturation = 1.15; e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.tonemap_exposure = 1.3; e.glow_enabled = true; e.glow_intensity = 0.3; e.glow_hdr_threshold = 2.5; e.ssao_enabled = true
	var we := WorldEnvironment.new(); we.environment = e; add_child(we)
	var f := MeshInstance3D.new(); var p := PlaneMesh.new(); p.size = Vector2(26, 26); f.mesh = p; f.material_override = Materials.surface("concrete", Color(0.045, 0.044, 0.042), 2.4, {"roughness": 0.42, "relief": 0.5}); add_child(f)
	for w in [[Vector3(0, 2.4, -7.5), 0.0, 26.0], [Vector3(-9, 2.4, 0), PI / 2, 26.0], [Vector3(9, 2.4, 0), -PI / 2, 26.0], [Vector3(0, 2.4, 9), PI, 26.0]]:
		var q := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(w[2], 4.8, 0.2); q.mesh = b; q.position = w[0]; q.rotation.y = w[1]; q.material_override = Materials.surface("brick", Color(0.050, 0.049, 0.047), 0.96); add_child(q)
	for x in [-6.5, 6.5]: var o := OmniLight3D.new(); o.position = Vector3(x, 1.9, 2.0); o.omni_range = 12.0; o.light_energy = 1.6; o.light_specular = 0.0; o.light_color = Color(1.0, 0.93, 0.84); add_child(o)
	for z in [-3.2, 0.0, 3.2]: # overhead tubes: visible fixture plus a matching area-style light
		var t := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(5.2, 0.05, 0.16); t.mesh = b; t.position = Vector3(0, 3.7, z); var em := StandardMaterial3D.new(); em.emission_enabled = true; em.emission = Color(1.0, 0.95, 0.88); em.emission_energy_multiplier = 4.0; t.material_override = em; t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(t)
		var l := SpotLight3D.new(); l.position = Vector3(0, 3.6, z); l.rotation.x = -PI / 2; l.spot_range = 9.0; l.spot_angle = 74.0; l.spot_attenuation = 0.8; l.light_energy = 6.0; l.light_specular = 0.12; l.light_color = Color(1.0, 0.95, 0.88); l.shadow_enabled = true; add_child(l)

## Reflection environment: a dark room with two long soft boxes. Only reflections see it.
static func _studio() -> Sky:
	var img := Image.create(256, 128, false, Image.FORMAT_RGBF)
	for y in 128:
		for x in 256:
			var v := 0.05 + 0.10 * (1.0 - y / 128.0) if y < 64 else 0.025; var u := absf(fposmod(x / 128.0, 1.0) - 0.5)
			if y > 16 and y < 40: v += 2.6 * smoothstep(0.30, 0.22, u)
			img.set_pixel(x, y, Color(v, v * 0.97, v * 0.92))
	var m := PanoramaSkyMaterial.new(); m.panorama = ImageTexture.create_from_image(img); var s := Sky.new(); s.sky_material = m; return s

func _process(dt: float) -> void:
	if _spin: _yaw += dt * 0.05
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and get_viewport().get_mouse_position().x > get_viewport().get_visible_rect().size.x * 0.5: _yaw -= Input.get_last_mouse_velocity().x * dt * 0.004
	var c := Vector3(0, 0.55, 0); cam.position = c + Vector3(sin(_yaw) * 6.9, 1.05, cos(_yaw) * 6.9); cam.look_at(c); cam.h_offset = -1.55

func _clear(title: String, back := true) -> void:
	for c in page.get_children(): page.remove_child(c); c.queue_free()
	if title: page.add_child(UiKit.label(title, 34, UiKit.TEXT, "SemiBold"))
	if back: _btn("Back", home)
func _btn(t: String, fn: Callable, note := "") -> Button:
	var b := UiKit.button(t, fn, 420); page.add_child(b)
	if note: page.add_child(UiKit.label(note, 18, UiKit.DIM))
	return b

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("pause"): home()
	elif e.is_action_pressed("help"): controls()

func controls() -> void: _clear("Controls"); page.add_child(PauseMenu.controls_table())

func home() -> void:
	_clear("", false); _btn("Drive Valley Stream", func() -> void: Session.start("valley_stream", "free")).grab_focus(); _btn("Races", races); _btn("Proving Ground", func() -> void: Session.start("proving_ground", "free")); _btn("Garage", garage); _btn("Time and weather: " + Atmosphere.PRESETS[Session.weather].name, _next_sky)
	_btn("Settings", func() -> void: _clear("Settings"); page.add_child(SettingsPanel.new())); _btn("Controls", controls); _btn("Quit", get_tree().quit)
func _next_sky() -> void: var k := Atmosphere.PRESETS.keys(); Session.weather = k[(k.find(Session.weather) + 1) % k.size()]; home()

func races() -> void:
	_clear("Races")
	for r in Session.races():
		var best: float = Session.store.data.best.get(r.id, INF)
		_btn(r.name, func() -> void: Session.start(r.area, r.id, r.get("sky", "")), "%s  %s%s" % [r.blurb, "%d rivals." % r.opponents.size() if r.opponents.size() else "", "  Best %s" % UiKit.clock(best) if best < INF else ""])

func garage() -> void:
	var d: Dictionary = Session.store.data; var s: Dictionary = Session.store.car(); _clear("Garage"); var spec: Dictionary = Session.store.spec(); var k := Garage.peak(spec); var set_ := VehicleVisual.styles(spec)
	var names: Array = VehicleSpec.CARS.map(func(id: String) -> String: return VehicleSpec.load_spec(id).name)
	_option("Car", names, VehicleSpec.CARS.find(d.car), func(i: int) -> void: d.car = VehicleSpec.CARS[i]; Session.store.save(); _show_car(); garage())
	page.add_child(UiKit.label("%s     $%d" % [spec.name, d.cash], 24, UiKit.ACCENT)); page.add_child(UiKit.label("%d hp   %d Nm   %d kg   %.1f kg per hp" % [k.hp, k.nm, k.kg, k.kg_per_hp], 20, UiKit.DIM))
	_pick("Paint", VehicleVisual.PAINTS.keys(), VehicleVisual.PAINTS.values().map(func(p): return p.name), "paint"); _pick("Wheels", set_.keys(), set_.values(), "wheel"); _pick("Rim finish", ["#8d9094", "#17181a", "#7a5a2e", "#d5d3cc"], ["Silver", "Black", "Bronze", "White"], "rim")
	page.add_child(UiKit.label("Parts", 26, UiKit.TEXT, "SemiBold"))
	for id in Garage.PARTS:
		var P: Dictionary = Garage.PARTS[id]; var lv := int(s.upgrades.get(id, 0)); var full: bool = lv >= P.levels.size(); var have: String = P.levels[lv - 1][0] if lv else "Stock"
		var b := _btn("%s: %s" % [P.name, have] + ("" if full else "     %s  $%d" % [P.levels[lv][0], P.levels[lv][1]]), func() -> void: if Garage.buy(d, s, id): Session.store.save(); garage())
		b.disabled = full or int(d.cash) < Garage.price(id, lv + 1)
	page.add_child(UiKit.label("Set-up", 26, UiKit.TEXT, "SemiBold"))
	for id in Garage.TUNE:
		var T: Dictionary = Garage.TUNE[id]; var h := HBoxContainer.new(); var l := UiKit.label(T.name, 20, UiKit.DIM); l.custom_minimum_size.x = 220; h.add_child(l); var sl := HSlider.new(); sl.min_value = -1; sl.max_value = 1; sl.step = 0.1; sl.value = s.setup.get(id, 0.0); sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER; h.add_child(sl)
		var v := UiKit.label("%+.0f %s" % [sl.value * T.scale, T.unit], 20); v.custom_minimum_size.x = 80; h.add_child(v); page.add_child(h)
		sl.value_changed.connect(func(x: float) -> void: s.setup[id] = x; v.text = "%+.0f %s" % [x * T.scale, T.unit]; Session.store.save())

func _pick(name_: String, ids: Array, names: Array, key: String) -> void:
	var s: Dictionary = Session.store.car()
	_option(name_, names, maxi(0, ids.find(s.look.get(key))), func(i: int) -> void: s.look[key] = ids[i]; visual.apply_look(s.look); Session.store.save())

func _option(name_: String, names: Array, at: int, fn: Callable) -> void:
	var h := HBoxContainer.new(); var l := UiKit.label(name_, 20, UiKit.DIM); l.custom_minimum_size.x = 120; h.add_child(l); var o := OptionButton.new(); o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for n in names: o.add_item(n)
	o.selected = at; h.add_child(o); page.add_child(h); o.item_selected.connect(fn, CONNECT_DEFERRED)
