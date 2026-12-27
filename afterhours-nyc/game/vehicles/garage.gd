class_name Garage
extends RefCounted
## Applies the player's upgrades and set-up to a vehicle spec. The result is an ordinary spec, so
## physics, tests and the UI all read the same numbers.

const PARTS := {
	"engine": {"name": "Engine", "levels": [["Intake and exhaust", 1200], ["Cams and remap", 2600], ["Turbo kit", 5200]]},
	"tires": {"name": "Tires", "levels": [["Sport compound", 900], ["Semi-slick", 2400]]},
	"brakes": {"name": "Brakes", "levels": [["Pads and lines", 600], ["Big brake kit", 1900]]},
	"weight": {"name": "Weight", "levels": [["Strip interior", 700], ["Light panels", 2800]]},
	"gearbox": {"name": "Gearbox", "levels": [["Short-throw", 800], ["Sequential", 3000]]},
	"diff": {"name": "Differential", "levels": [["1.5-way limited slip", 1400]]},
}
const TUNE := {"ride": {"name": "Ride height", "unit": "mm", "scale": 30.0}, "stiff": {"name": "Suspension stiffness", "unit": "%", "scale": 30.0}, "final": {"name": "Final drive", "unit": "%", "scale": 12.0}, "bias": {"name": "Brake balance, front", "unit": "%", "scale": 6.0}}

static func build(base: Dictionary, car: Dictionary) -> Dictionary:
	var s: Dictionary = base.duplicate(true); var up: Dictionary = car.get("upgrades", {}); var t: Dictionary = car.get("setup", {})
	var e := int(up.get("engine", 0))
	if e > 0:
		var gain: float = [1.0, 1.07, 1.16, 1.18][e]
		for p in s.engine.torque_curve: p[1] *= gain
		if e >= 2: s.engine.redline_rpm += 300; s.engine.limiter_rpm += 300; s.engine.torque_curve[-1][0] += 300
		if e >= 3: s.engine.turbo = {"gain": 0.38, "spool_rpm": 3200, "spool_time": 0.75}; s.drivetrain.clutch_nm = 720
	var g: float = [1.0, 1.05, 1.11][int(up.get("tires", 0))]
	for a in ["front", "rear"]: s.tires[a].mu *= g
	s.brakes.max_nm *= [1.0, 1.10, 1.24][int(up.get("brakes", 0))]
	s.mass_kg -= [0, 45, 115][int(up.get("weight", 0))]
	s.drivetrain.shift_time *= [1.0, 0.72, 0.38][int(up.get("gearbox", 0))]
	if int(up.get("diff", 0)): s.drivetrain.diff = {"preload_nm": 90, "power_lock": 0.55, "coast_lock": 0.32}
	s.suspension.rest_length += clampf(t.get("ride", 0.0), -1, 1) * 0.03
	var k: float = 1.0 + clampf(t.get("stiff", 0.0), -1, 1) * 0.30
	for a in ["front", "rear"]:
		for q in ["spring", "arb"]: s.suspension[a][q] *= k
		for q in ["bump", "rebound"]: s.suspension[a][q] *= sqrt(k)
	s.drivetrain.final_drive *= 1.0 + clampf(t.get("final", 0.0), -1, 1) * 0.12
	s.brakes.front_bias = clampf(s.brakes.front_bias + clampf(t.get("bias", 0.0), -1, 1) * 0.06, 0.4, 0.85)
	return s

static func peak(s: Dictionary) -> Dictionary:
	var hp := 0.0; var nm := 0.0; var boost := 1.0 + float(s.engine.get("turbo", {}).get("gain", 0.0))
	for p in s.engine.torque_curve:
		if p[0] > s.engine.redline_rpm: continue
		nm = maxf(nm, p[1] * boost); hp = maxf(hp, p[1] * boost * p[0] / 7127.0)
	return {"hp": roundi(hp), "nm": roundi(nm), "kg": roundi(s.mass_kg), "kg_per_hp": s.mass_kg / hp}

static func price(part: String, level: int) -> int: return PARTS[part].levels[level - 1][1]

static func buy(save: Dictionary, car: Dictionary, part: String) -> bool:
	var next := int(car.upgrades.get(part, 0)) + 1
	if next > PARTS[part].levels.size() or int(save.cash) < price(part, next): return false
	save.cash = int(save.cash) - price(part, next); car.upgrades[part] = next; return true
