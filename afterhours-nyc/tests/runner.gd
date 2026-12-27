extends Node3D
## Test entry point:  godot --headless --fixed-fps 60 res://tests/runner.tscn -- <suite> [args]
## Exit code is the number of failed checks. Each suite can run in its own process.

const SUITES := {"unit": "res://tests/test_unit.gd", "vehicle": "res://tests/test_vehicle.gd", "world": "res://tests/test_world.gd", "game": "res://tests/test_game.gd"}

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var suite: String = args[0] if args.size() else "unit"
	var s: TestSuite = load(SUITES[suite]).new()
	s.args = args.slice(1)
	add_child(s)
	await get_tree().physics_frame
	await s.run()
	print("[%s] %d passed, %d failed" % [suite + (" " + " ".join(s.args) if s.args.size() else ""), s.passed, s.failed])
	get_tree().quit(mini(s.failed, 100))
