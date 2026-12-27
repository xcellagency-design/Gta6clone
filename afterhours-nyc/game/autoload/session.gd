extends Node
## What the player is doing right now (area, activity, weather) and their saved progress.

const SCENE := "res://game/world/drive.tscn"
const MENU := "res://game/ui/main_menu.tscn"
const AREAS := {"valley_stream": "Valley Stream", "proving_ground": "Proving Ground"}
var area := "valley_stream"
var activity := "free"  # "free" or a race id
var weather := "after_rain"
var store := SaveStore.new()

func _ready() -> void:
	store.persist = DisplayServer.get_name() != "headless"
	store.load_file()
	# launch straight into an activity:  afterhours.x86_64 -- --start=free|proving_ground|<race id>
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--start="): _start_by_name.call_deferred(a.trim_prefix("--start="))

func _start_by_name(id: String) -> void:
	if id == "free": start("valley_stream")
	elif AREAS.has(id): start(id)
	else:
		for r in races(): if r.id == id: start(r.area, id, r.get("sky", "")); return
		push_error("--start=%s: no such activity" % id)

func start(area_id: String, what := "free", sky := "") -> void:
	area = area_id; activity = what
	if sky: weather = sky
	get_tree().paused = false; get_tree().change_scene_to_file(SCENE)

func to_menu() -> void: get_tree().paused = false; get_tree().change_scene_to_file(MENU)

static func races(for_area := "") -> Array:
	var out := []
	for f in DirAccess.get_files_at("res://data/races"):
		if not f.ends_with(".json"): continue
		var d := VehicleSpec.read_json("res://data/races/" + f)
		if d and (for_area == "" or d.area == for_area): out.append(d)
	out.sort_custom(func(a, b): return a.get("order", 99) < b.get("order", 99))
	return out
