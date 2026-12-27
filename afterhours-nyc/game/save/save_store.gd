class_name SaveStore
extends RefCounted
## Versioned progress: garage choices, cash and race results. Writes to a temporary file and
## renames, and keeps the previous file, so a crash while saving cannot destroy progress.

const PATH := "user://save.json"
const VERSION := 1
var persist := true
var path := PATH
var data := fresh()

static func fresh() -> Dictionary:
	return {"version": VERSION, "cash": 4000, "look": {"paint": "bordeaux", "wheel": "split5", "rim": "#8d9094"}, "setup": {"ride": 0.0, "stiff": 0.0, "final": 0.0, "bias": 0.0}, "upgrades": {}, "best": {}, "wins": {}}

func load_file() -> bool:
	for p in [path, path + ".bak"]:
		if not FileAccess.file_exists(p): continue
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		if d is Dictionary and int(d.get("version", 0)) >= 1 and int(d.version) <= VERSION:
			var f := fresh()
			for k in f:
				if d.has(k) and (typeof(d[k]) == typeof(f[k]) or (f[k] is int and d[k] is float)): f[k] = int(d[k]) if f[k] is int else d[k]
			data = f; return true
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
