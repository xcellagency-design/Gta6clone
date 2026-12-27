class_name TestSuite
extends Node3D
var passed := 0
var failed := 0
var args: PackedStringArray
func run() -> void: pass
func check(ok: bool, what: String) -> bool:
	if ok: passed += 1
	else: failed += 1
	print(("  ok   " if ok else "  FAIL ") + what)
	return ok
func between(v: float, lo: float, hi: float, what: String) -> bool:
	return check(v >= lo and v <= hi, "%s = %.3f (expected %.3f..%.3f)" % [what, v, lo, hi])
func ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame
