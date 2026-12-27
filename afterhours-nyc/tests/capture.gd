extends Node
## Renders named shots of the real scenes to PNG.
##   godot --path . res://tests/capture.tscn -- out=DIR shot=a,b
## Each shot: area, activity, weather, optional place [x, z, yaw], camera, seconds to drive.

const SHOTS := {
	"car_front": {"menu": true, "yaw": 0.62, "bare": true}, "car_rear": {"menu": true, "yaw": 3.75, "bare": true, "lit": true}, "car_nose": {"menu": true, "yaw": 0.25, "bare": true, "near": 3.4, "lit": true}, "cockpit_night": {"cam": "cockpit"},
	"slide_day": {"draw": 26, "area": "proving_ground", "sky": "day", "drive": 2.4, "slide": 0.35, "eye": [3.4, 1.5, -7.0], "look": [0, 0.4, 0]}, "slide_night": {"draw": 26, "sky": "clear_night", "drive": 2.4, "slide": 0.35, "eye": [3.6, 1.4, -6.6], "look": [0, 0.4, 0]},
	"spray": {"draw": 36, "sky": "night_rain", "drive": 5.0, "eye": [2.6, 1.0, -7.5], "look": [0, 0.5, 0]}, "spray_day": {"draw": 36, "sky": "overcast", "wet": 1.0, "drive": 5.0, "eye": [3.0, 1.1, -7.5], "look": [0, 0.5, 0]},
	"house_day": {"street": "North Grove Street", "near": [0, 0], "sky": "day", "eye": [-4.0, 1.7, 3.0], "look": [-13, 1.9, 13]}, "house_night": {"street": "North Grove Street", "near": [0, 0], "eye": [-4.0, 1.7, 3.0], "look": [-13, 1.9, 13]},
	"shop_day": {"street": "Rockaway Avenue", "near": [300, 500], "sky": "overcast", "eye": [-1.0, 1.7, 4.0], "look": [-13, 2.0, 12]}, "shop_night": {"street": "Rockaway Avenue", "near": [300, 500], "eye": [-1.0, 1.7, 4.0], "look": [-13, 2.0, 12]},
	"grass_day": {"street": "North Grove Street", "near": [0, 0], "sky": "day", "eye": [-4.6, 0.75, -1.0], "look": [-6.2, 0.1, 6]}, "parked_day": {"street": "North Grove Street", "near": [0, 0], "sky": "day", "eye": [-0.5, 1.5, 3.0], "look": [3.0, 0.7, 9.0]},
	"menu": {"menu": true}, "garage": {"menu": true, "page": "garage"}, "races": {"menu": true, "page": "races"},
	"spawn_night": {}, "spawn_day": {"sky": "overcast"}, "spawn_clear": {"sky": "day"},
	"drive_night": {"drive": 4.0}, "drive_rain": {"sky": "night_rain", "drive": 3.0}, "dusk": {"sky": "dusk", "drive": 2.5},
	"proving": {"area": "proving_ground", "sky": "day", "drive": 3.0}, "proving_night": {"area": "proving_ground", "drive": 3.0},
	"race": {"race": "central_run", "wait": 0.4}, "race_go": {"race": "central_run", "wait": 8.0}, "race_mid": {"race": "central_run", "wait": 26.0, "auto": true}, "race_day": {"race": "sunrise_loop", "sky": "day", "wait": 20.0, "auto": true},
	"orbit_front": {"cam": "orbit", "yaw": 0.55, "hud": false}, "orbit_rear": {"cam": "orbit", "yaw": 3.75, "hud": false}, "orbit_day": {"cam": "orbit", "yaw": 0.55, "sky": "overcast", "hud": false}, "orbit_rear_day": {"cam": "orbit", "yaw": 3.75, "sky": "overcast", "hud": false},
	"cockpit": {"cam": "cockpit", "sky": "overcast"}, "hood": {"cam": "hood"},
	"merrick": {"street": "West Merrick Road", "near": [150, 90]}, "merrick_day": {"street": "West Merrick Road", "near": [150, 90], "sky": "overcast"},
	"rockaway_day": {"street": "Rockaway Avenue", "near": [300, 500], "sky": "overcast"}, "rockaway": {"street": "Rockaway Avenue", "near": [300, 500]},
	"residential_day": {"street": "North Grove Street", "near": [0, 0], "sky": "day"}, "residential": {"street": "North Grove Street", "near": [0, 0]},
	"sunrise": {"street": "West Sunrise Highway", "near": [-300, 600]}, "sunrise_day": {"street": "West Sunrise Highway", "near": [-300, 600], "sky": "overcast"},
	"telemetry": {"drive": 3.0, "tele": true, "sky": "overcast"}, "aerial": {"sky": "day", "aerial": true, "hud": false}, "aerial_night": {"aerial": true, "hud": false},
}
var out := "builds/shots"

func _ready() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.split("=", true, 1); if kv.size() == 2: a[kv[0]] = kv[1]
	out = a.get("out", out); DirAccess.make_dir_recursive_absolute(out); Settings.persist = false; Session.store.persist = false; Session.store.data = SaveStore.fresh(); Settings.set_value("quality", int(a.get("quality", "1"))); Settings.set_value("vsync", false)
	for n in a.get("shot", "spawn_night").split(","):
		var t := Time.get_ticks_msec()
		if not SHOTS.has(n): push_error("unknown shot " + n); continue
		await _shoot(n, SHOTS[n]); print("shot %s %.1fs" % [n, (Time.get_ticks_msec() - t) / 1000.0])
	get_tree().quit()

func _shoot(n: String, s: Dictionary) -> void:
	get_viewport().disable_3d = true; RenderingServer.render_loop_enabled = false  # software rendering is slow: draw 3D only for the frames that make the picture
	if s.has("menu"):
		var m: Node = load("res://game/ui/main_menu.tscn").instantiate(); add_child(m)
		if s.has("page"): m.call(s.page)
		m._spin = false; if s.has("bare"): m.layer.visible = false
		if s.has("yaw"): m._yaw = s.yaw; if s.get("lit", false): m.visual.set_lights(true)
		if s.has("near"): m.set_process(false); m.cam.position = Vector3(sin(s.yaw) * s.near, 0.85, 0.5 + cos(s.yaw) * s.near); m.cam.look_at(Vector3(0, 0.5, 1.2))
		get_viewport().disable_3d = false; RenderingServer.render_loop_enabled = true; await _frames(4); await _save(n); m.queue_free(); await _frames(2); return
	Session.area = s.get("area", "valley_stream"); Session.activity = s.get("race", "free"); Session.weather = s.get("sky", "after_rain")
	var d: Drive = load("res://game/world/drive.tscn").instantiate(); add_child(d)
	d.input.set_physics_process(false)
	if s.has("street"):
		var h := d.streamer.graph.find_street(s.street, Vector2(s.near[0], s.near[1])); var p: Vector2 = h.point; var q: Vector2 = h.dir; p += Vector2(-q.y, q.x) * h.edge.width * 0.2
		if h.edge.oneway: p = h.point
		d.player.place(Transform3D(Basis(Vector3.UP, atan2(q.x, q.y)), Vector3(p.x, d.streamer.ground_height(p.x, p.y) + 0.05, p.y))); d.streamer.set_focus(d.player.global_position, Vector3.ZERO); d.streamer.load_now(330.0)
	else: d.streamer.load_now(260.0)
	if s.has("cam"): d.camera.mode = s.cam; d.camera.orbit_yaw = s.get("yaw", 0.6)
	if s.get("tele", false): d.hud.show_telemetry(true); d.hud.show_streaming(true)
	if s.has("hud"): d.hud.root.visible = s.hud
	d.hud._note_t = 0.0; d.camera.snap()
	if s.has("drive"):
		var h := d.streamer.graph.nearest(Vector2(d.player.global_position.x, d.player.global_position.z)); if h: d.player.throttle = 1.0
		await _ticks(int(s.drive * 120)); d.player.throttle = 0.6
	if s.has("wet"): for c in [d.player] + d.rivals: c.wetness = s.wet; RenderingServer.global_shader_parameter_set("wetness", s.wet)
	if s.has("slide"): d.player.throttle = 1.0; d.player.steer = s.get("steer", 0.9); d.player.handbrake = 1.0; await _ticks(int(s.slide * 120)); await _ticks(10)
	if s.has("auto"): var ai := AiDriver.new(); ai.car = d.player; ai.line = d.race.line; ai.index = d.race.entrants[0].index; ai.skill = 0.97; ai.others = d.race.entrants.map(func(e): return e.car); d.race.add_child(ai); ai.active = true
	if s.has("wait"): await _ticks(int(s.wait * 120))
	if s.has("aerial"): d.camera.set_process(false); d.camera.global_position = d.player.global_position + Vector3(70, 95, 150); d.camera.look_at(d.player.global_position + Vector3(0, 0, -60)); d.camera.fov = 55; d.camera.set_physics_process(false)
	if s.has("eye"): d.camera.set_process(false); d.camera.set_physics_process(false); d.camera.fov = 58; d.camera.top_level = true; d.hud.root.visible = false
	for i in (60 if s.has("eye") and not s.has("drive") else 0): await get_tree().process_frame   # let grass jobs finish
	get_viewport().disable_3d = false; RenderingServer.render_loop_enabled = true
	for i in s.get("draw", 0): _hold(d, s); await get_tree().process_frame   # GPU particles only advance on drawn frames
	if s.has("eye"): _hold(d, s)
	for i in 5:
		if s.has("eye"): _hold(d, s)
		await get_tree().process_frame
	await _save(n); d.queue_free(); await _frames(2)

func _hold(d: Drive, s: Dictionary) -> void:
	var t := d.player.global_transform; t.basis = Basis(Vector3.UP, atan2(t.basis.z.x, t.basis.z.z)); d.camera.global_position = t * Vector3(s.eye[0], s.eye[1], s.eye[2]); d.camera.look_at(t * Vector3(s.look[0], s.look[1], s.look[2]))
func _frames(n: int) -> void: for i in n: await get_tree().process_frame
func _ticks(n: int) -> void: for i in n: await get_tree().physics_frame
func _save(n: String) -> void:
	await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(out.path_join(n + ".png"))
