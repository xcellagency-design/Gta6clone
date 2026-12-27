class_name Drive
extends Node3D
## The driving scene: builds the area, the player's car, rivals, camera and HUD, and runs either
## free roam or a race as chosen in Session.

signal ready_to_drive
var streamer := WorldStreamer.new()
var sky: Atmosphere
var lamps: StreetLights
var cover: GroundCover
var ambient: AmbientFx
var traffic: Traffic
var walkers: Pedestrians
var player: VehicleController
var look: VehicleVisual
var input := PlayerInput.new()
var camera := DriveCamera.new()
var hud: Hud
var race: Race
var pause: PauseMenu
var rivals: Array[VehicleController] = []
var visuals := true
var _sound := {}

func _ready() -> void:
	visuals = DisplayServer.get_name() != "headless"
	add_child(streamer)
	if not streamer.setup(Session.area, visuals): push_error("area '%s' failed to load" % Session.area); Session.to_menu(); return
	var def := {}
	if Session.activity != "free":
		for r in Session.races(): if r.id == Session.activity: def = r
	if visuals:
		streamer.props.preload_all(); Materials.setup_shared(); sky = Atmosphere.new(); add_child(sky); sky.apply(Session.weather)
		lamps = StreetLights.new(); add_child(lamps); var q: int = Settings.get_value("quality"); lamps.setup(streamer, [10, 20, 28][q], [0, 1, 4][q])
		cover = GroundCover.new(); add_child(cover); cover.setup(streamer); ambient = AmbientFx.new(); add_child(ambient); ambient.setup(streamer)
		streamer.view_radius = [230.0, 330.0, 430.0][q]
	var bar := Barriers.new(); add_child(bar); bar.setup(streamer, visuals)
	if def: race = Race.new(); add_child(race); if not race.setup(def, streamer.graph, streamer.ground_height, visuals): race.queue_free(); race = null
	var at := race.grid_slot(def.opponents.size()) if race else free_spawn()
	player = spawn(at, Garage.build(VehicleSpec.load_spec("halloran_vesper"), Session.store.data), Settings.get_value("preset"))
	add_child(input); input.car = player
	if visuals:
		look = dress(player, Session.store.data.look, true)
		add_child(camera); camera.attach(player); camera.current = true
		hud = Hud.new(); add_child(hud); hud.setup(player, streamer); hud.minimap.race = race
		pause = PauseMenu.new(); add_child(pause); pause.drive = self
		for n in ["city", "rain"]: var p := AudioStreamPlayer.new(); p.stream = VehicleAudio.stream(n, true); add_child(p); p.play(); _sound[n] = p
	_public_life()
	if race:
		race.add_entrant(player, "You")
		for i in def.opponents.size():
			var o: Array = def.opponents[i]; var c := spawn(race.grid_slot(i), VehicleSpec.load_spec("halloran_vesper"), "street"); rivals.append(c); race.add_entrant(c, o[0], o[1])
			if visuals: dress(c, {"paint": o[2], "wheel": ["mesh8", "solid6", "split5"][i % 3]}, false)
		race.finished.connect(_on_finished)
		if hud: hud.minimap.rivals = rivals
	set_weather(Session.weather)
	streamer.set_focus(player.global_position, Vector3.ZERO); streamer.load_now(150.0 if visuals else 100.0)
	if camera.is_inside_tree(): camera.snap()
	Settings.changed.connect(_on_setting)
	if traffic: traffic.populate(); walkers.populate()
	ready_to_drive.emit()

## Traffic and people live in the town, not on the proving ground. Races run on closed roads.
func _public_life() -> void:
	if Session.area == "proving_ground": return
	traffic = Traffic.new(); add_child(traffic); traffic.setup(streamer, [player])
	if sky: traffic.clock_from = sky.clock; traffic.camera = camera
	walkers = Pedestrians.new(); add_child(walkers); walkers.setup(streamer, traffic, [player])
	if race: traffic.set_level(0); walkers.crossing = false
	if visuals: walkers.camera = camera; var a := TrafficView.new(); add_child(a); a.setup(traffic); var b := PeopleView.new(); add_child(b); b.setup(walkers)

func free_spawn() -> Transform3D:
	var s: Dictionary = streamer.manifest.get("spawns", {}).get("default", {})
	if s: return Transform3D(Basis(Vector3.UP, deg_to_rad(s.yaw_deg)), Vector3(s.x, streamer.ground_height(s.x, s.z) + 0.05, s.z))
	# Valley Stream: right-hand lane of North Central Avenue
	var h := streamer.graph.find_street("North Central Avenue", Vector2(-486, -538)); var d: Vector2 = h.dir; var p: Vector2 = h.point
	if d.y > 0.0: d = -d  # head north
	p += Vector2(-d.y, d.x) * (h.edge.width * 0.25 - 0.4)
	return Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)), Vector3(p.x, streamer.ground_height(p.x, p.y) + 0.05, p.y))

func spawn(t: Transform3D, spec: Dictionary, preset: String) -> VehicleController:
	var c := VehicleController.new(); c.configure(spec, VehicleSpec.load_preset(preset)); add_child(c); c.place(t); return c

func dress(c: VehicleController, l: Dictionary, is_player: bool) -> VehicleVisual:
	var v := VehicleVisual.new(); c.add_child(v); v.setup(c, l, is_player); v.set_lights(Atmosphere.PRESETS[Session.weather].night > 0.3)
	var a := VehicleAudio.new(); c.add_child(a); a.setup(c, is_player)
	var f := VehicleFx.new(); c.add_child(f); f.setup(c, is_player); return v

func set_weather(id: String) -> void:
	Session.weather = id; var p: Dictionary = Atmosphere.PRESETS.get(id, Atmosphere.PRESETS.after_rain)
	for c in [player] + rivals: if c: c.wetness = p.wet
	if traffic: traffic.night = p.night; walkers.set_rain(p.rain)
	if sky:
		sky.apply(id)
		for c in [player] + rivals:
			for v in c.get_children(): if v is VehicleVisual: v.set_lights(p.night > 0.3)
	if _sound: _sound.city.volume_db = -30.0; _sound.rain.volume_db = linear_to_db(maxf(0.0001, p.rain * 0.30))

func _on_setting(k: String) -> void:
	if k == "motion_blur" and sky: sky.apply_quality()
	elif k == "quality" and sky: sky.apply_quality(); cover.apply_quality(); streamer.view_radius = [230.0, 330.0, 430.0][Settings.get_value("quality")]
	elif k == "traffic" and traffic and race == null: traffic.set_level(Settings.get_value(k))
	elif k == "pedestrians" and walkers: walkers.set_level(Settings.get_value(k))
	elif k == "preset": player.preset = VehicleSpec.load_preset(Settings.get_value("preset"))

func _physics_process(_dt: float) -> void:
	if player == null: return
	streamer.set_focus(player.global_position, player.linear_velocity)
	if player.global_position.y < streamer.ground_height(player.global_position.x, player.global_position.z) - 6.0: player.recover()

func _process(dt: float) -> void:
	if player == null or not visuals: return
	sky.follow(camera.global_position, player.linear_velocity, dt)
	lamps.update(camera.global_position, -camera.global_basis.z, sky.night, dt); cover.update(camera.global_position, dt); ambient.update(camera.global_position, player, sky, dt)

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("cycle_weather"):
		var ks := Atmosphere.PRESETS.keys(); var n: String = ks[(ks.find(Session.weather) + 1) % ks.size()]; set_weather(n); Events.notify.emit(Atmosphere.PRESETS[n].name, 1.6)
	elif e.is_action_pressed("cycle_blur"): var b: int = (Settings.get_value("motion_blur") + 1) % 3; Settings.set_value("motion_blur", b); Events.notify.emit("Motion blur: " + MotionBlur.LEVELS[b].to_lower(), 1.6)
	elif e.is_action_pressed("cycle_traffic"): _cycle_traffic()
	elif e.is_action_pressed("toggle_lights") and look: look.set_lights(not look.lights_on)
	elif e.is_action_pressed("reset_car") and race and race.state == Race.RUNNING: race.retire_to_track(race.entrants[0])
	elif e.is_action_pressed("screenshot") and visuals:
		var path := "user://shot_%d.png" % Time.get_unix_time_from_system(); get_viewport().get_texture().get_image().save_png(path); Events.notify.emit("Saved " + ProjectSettings.globalize_path(path), 3.0)

func _cycle_traffic() -> void:
	if race or traffic == null: Events.notify.emit("No traffic here: closed roads" if race else "No traffic on the proving ground", 1.8); return
	var n: int = (Settings.get_value("traffic") + 1) % 4; Settings.set_value("traffic", n); Events.notify.emit("Traffic: " + ["off", "light", "normal", "heavy"][n], 1.6)

func _on_finished(r: Dictionary) -> void:
	r.best = Session.store.record(r.race, r.time, r.place, r.prize); input.enabled = false; player.brake = 0.4
	if pause: pause.show_result(r)
