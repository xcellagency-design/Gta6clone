class_name VehicleSpec
extends RefCounted
## Loads and validates a data/vehicles/*.json definition.

const SCHEMA := 1
const REQUIRED := ["id", "name", "mass_kg", "com", "body_size", "wheels", "suspension", "tires", "engine", "drivetrain", "brakes", "steering", "aero"]

static func read_json(path: String) -> Dictionary:
	var txt := FileAccess.get_file_as_string(path)
	var d: Variant = JSON.parse_string(txt)
	if d is Dictionary:
		return d
	push_error("Invalid JSON: " + path)
	return {}

static func load_spec(id: String) -> Dictionary:
	var d := read_json("res://data/vehicles/%s.json" % id)
	var problems := validate(d)
	for p in problems:
		push_error("%s: %s" % [id, p])
	return d if problems.is_empty() else {}

static func load_preset(id: String) -> Dictionary:
	var d := read_json("res://data/vehicles/handling_presets.json")
	return d.presets.get(id, d.presets[d.default])

static func validate(d: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if int(d.get("schema", 0)) != SCHEMA:
		out.append("schema must be %d" % SCHEMA)
	for k in REQUIRED:
		if not d.has(k):
			out.append("missing '%s'" % k)
	if not out.is_empty():
		return out
	if d.mass_kg < 300 or d.mass_kg > 6000:
		out.append("mass_kg out of range")
	if d.drivetrain.gears.is_empty():
		out.append("needs at least one gear")
	for i in range(1, d.drivetrain.gears.size()):
		if d.drivetrain.gears[i] >= d.drivetrain.gears[i - 1]:
			out.append("gear ratios must descend")
	var last := -1.0
	for p in d.engine.torque_curve:
		if p[0] <= last:
			out.append("torque curve rpm must ascend")
		last = p[0]
	if d.drivetrain.layout not in ["rwd", "fwd", "awd"]:
		out.append("unknown layout")
	if d.wheels.front_z <= d.wheels.rear_z:
		out.append("front axle must be ahead of rear axle")
	if d.brakes.front_bias < 0.3 or d.brakes.front_bias > 0.9:
		out.append("front_bias out of range")
	return out
