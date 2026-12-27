class_name SaveStore
extends RefCounted
## Versioned progress: garage choices, cash and race results. Writes to a temporary file and
## renames, and keeps the previous file, so a crash while saving cannot destroy progress.

const PATH := "user://save.json"
const VERSION := 2
var persist := true
var path := PATH
var data := fresh()

static func fresh() -> Dictionary:
	return {"version": VERSION, "cash": 4000, "car": VehicleSpec.CARS[0], "garage": {}, "best": {}, "wins": {}}

## Paint, wheels, set-up and parts of one car, by default the chosen one.
func car(id := "") -> Dictionary:
	if id == "": id = data.car
	if not data.garage.has(id): data.garage[id] = {}
	var c: Dictionary = data.garage[id]; var d := {"look": {"paint": "bordeaux" if id == VehicleSpec.CARS[0] else "verdigris", "wheel": "", "rim": "#8d9094"}, "setup": {"ride": 0.0, "stiff": 0.0, "final": 0.0, "bias": 0.0}, "upgrades": {}}
	for k in d: if not c.get(k) is Dictionary: c[k] = d[k]
	return c
func spec() -> Dictionary: return Garage.build(VehicleSpec.load_spec(data.car), car())

func load_file() -> bool:
	for p in [path, path + ".bak"]:
		if not FileAccess.file_exists(p): continue
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		if d is Dictionary and int(d.get("version", 0)) >= 1 and int(d.version) <= VERSION:
			var f := fresh()
			for k in f:
				if d.has(k) and (typeof(d[k]) == typeof(f[k]) or (f[k] is int and d[k] is float)): f[k] = int(d[k]) if f[k] is int else d[k]
			if int(d.version) < 2:  # one car only: its choices stood at the top level
				var v := {}
				for k in ["look", "setup", "upgrades"]: if d.get(k) is Dictionary: v[k] = d[k]
				f.garage = {VehicleSpec.CARS[0]: v}
			if not f.car in VehicleSpec.CARS: f.car = VehicleSpec.CARS[0]
			f.version = VERSION; data = f; return true
	return false

func save() -> bool:
	if not persist: return false
	var tmp := path + ".tmp"; var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null: return false
	f.store_string(JSON.stringify(data, " ")); f.close()
	var dir := DirAccess.open(path.get_base_dir())
	if FileAccess.file_exists(path): dir.rename(path, path + ".bak")
	return dir.rename(tmp, path) == OK

## Returns true when the time is a new best. Lower is better.
func record(race: String, seconds: float, place: int, prize: int) -> bool:
	var best: float = data.best.get(race, INF); var better := seconds < best
	if better: data.best[race] = seconds
	if place == 1: data.wins[race] = int(data.wins.get(race, 0)) + 1
	data.cash = int(data.cash) + prize; save(); return better
