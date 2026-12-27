extends Node
## Renders named shots of the real scenes to PNG.
##   godot --path . res://tests/capture.tscn -- out=DIR shot=a,b
## Each shot: area, activity, weather, optional place [x, z, yaw], camera, seconds to drive.

const SHOTS := {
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
	get_viewport().disable_3d = true  # software rendering is slow: draw 3D only for the frames that make the picture
	if s.has("menu"):
		var m: Node = load("res://game/ui/main_menu.tscn").instantiate(); add_child(m)
		if s.has("page"): m.call(s.page)
		m._spin = false; get_viewport().disable_3d = false; await _frames(4); await _save(n); m.queue_free(); await _frames(2); return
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
	if s.has("auto"): var ai := AiDriver.new(); ai.car = d.player; ai.line = d.race.line; ai.index = d.race.entrants[0].index; ai.skill = 0.97; ai.others = d.race.entrants.map(func(e): return e.car); d.race.add_child(ai); ai.active = true
	if s.has("wait"): await _ticks(int(s.wait * 120))
	if s.has("aerial"): d.camera.set_process(false); d.camera.global_position = d.player.global_position + Vector3(70, 95, 150); d.camera.look_at(d.player.global_position + Vector3(0, 0, -60)); d.camera.fov = 55; d.camera.set_physics_process(false)
	get_viewport().disable_3d = false; await _frames(5); await _save(n); d.queue_free(); await _frames(2)

func _frames(n: int) -> void: for i in n: await get_tree().process_frame
func _ticks(n: int) -> void: for i in n: await get_tree().physics_frame
func _save(n: String) -> void:
	await RenderingServer.frame_post_draw; get_viewport().get_texture().get_image().save_png(out.path_join(n + ".png"))
