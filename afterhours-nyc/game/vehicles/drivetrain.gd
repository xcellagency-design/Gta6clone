class_name Drivetrain
extends RefCounted
## Engine, clutch, gearbox, differentials and wheel spin. Integrated in substeps because
## wheel spin against a stiff tyre is far faster than the rigid body.

var gear := 1  # -1 reverse, 0 neutral, 1..n
var engine_w := 90.0  # rad/s
var boost := 0.0
var clutch := 1.0  # 0 open, 1 closed
var shift_timer := 0.0
var shift_cool := 0.0
var limiter := 0.0
var engine_torque := 0.0
var auto := true
var wheel_w := PackedFloat64Array([0, 0, 0, 0])

var _spec: Dictionary
var _rpm := PackedFloat32Array()
var _tq := PackedFloat32Array()
var _iw := 1.1
var _ie := 0.16
var _pending := 1
var _electric := false

func setup(spec: Dictionary) -> void:
	_spec = spec
	_rpm.clear(); _tq.clear()
	for p in spec.engine.torque_curve:
		_rpm.append(p[0]); _tq.append(p[1])
	_iw = spec.wheels.inertia
	_ie = spec.engine.inertia
	_electric = spec.engine.type == "electric"
	engine_w = idle_w()

func reset() -> void:
	gear = 1; engine_w = idle_w(); boost = 0.0; clutch = 1.0; shift_timer = 0.0; shift_cool = 0.0
	wheel_w = PackedFloat64Array([0, 0, 0, 0])

func idle_w() -> float: return _spec.engine.idle_rpm * TAU / 60.0
func rpm() -> float: return engine_w * 60.0 / TAU
func gear_count() -> int: return _spec.drivetrain.gears.size()
func shifting() -> bool: return shift_timer > 0.0

func ratio(g: int = gear) -> float:
	if g == 0: return 0.0
	var d: Dictionary = _spec.drivetrain
	return (-float(d.reverse) if g < 0 else float(d.gears[g - 1])) * float(d.final_drive)

func full_torque(at_rpm: float) -> float:
	var n := _rpm.size()
	if at_rpm <= _rpm[0]: return _tq[0]
	for i in range(1, n):
		if at_rpm <= _rpm[i]:
			return lerpf(_tq[i - 1], _tq[i], (at_rpm - _rpm[i - 1]) / (_rpm[i] - _rpm[i - 1]))
	return _tq[n - 1]

func request_gear(g: int) -> void:
	g = clampi(g, -1, gear_count())
	if g == gear or shift_timer > 0.0: return
	_pending = g
	shift_timer = _spec.drivetrain.shift_time if g > 0 and gear > 0 else 0.12
	shift_cool = 0.45

func _driven_speed() -> float:
	match _spec.drivetrain.layout:
		"fwd": return (wheel_w[0] + wheel_w[1]) * 0.5
		"awd": return (wheel_w[0] + wheel_w[1] + wheel_w[2] + wheel_w[3]) * 0.25
	return (wheel_w[2] + wheel_w[3]) * 0.5

## Once per physics tick: gear choice, clutch and turbo state.
func update(dt: float, throttle: float, road_speed: float, slip_driven: float) -> void:
	shift_cool = maxf(0.0, shift_cool - dt)
	if shift_timer > 0.0:
		shift_timer -= dt
		clutch = 0.0
		if shift_timer <= 0.0: gear = _pending
	else:
		clutch = minf(1.0, clutch + dt * 9.0)
	var red: float = _spec.engine.redline_rpm
	if auto and shift_timer <= 0.0 and shift_cool <= 0.0 and gear > 0:
		# judge by road speed, not wheel speed, so wheelspin does not trigger upshifts
		var wr: float = _spec.wheels.radius
		var up := lerpf(0.52, 0.965, throttle) * red
		var road_rpm := absf(road_speed) / wr * ratio() * 60.0 / TAU
		if gear < gear_count() and road_rpm > up and slip_driven < 2.5:
			request_gear(gear + 1)
		elif gear > 1:
			var lower := absf(road_speed) / wr * ratio(gear - 1) * 60.0 / TAU
			if lower < lerpf(0.34, 0.80, throttle) * red: request_gear(gear - 1)
	var tb: Dictionary = _spec.engine.get("turbo", {})
	if tb and tb.gain > 0.0:
		var target := throttle * clampf((rpm() - 1200.0) / (float(tb.spool_rpm) - 1200.0), 0.0, 1.0)
		boost = move_toward(boost, target, dt / float(tb.spool_time) * (1.0 if target > boost else 3.0))

## Engine + clutch for one substep. Returns torque delivered to the driven axle(s), N·m.
func engine_step(dt: float, throttle: float) -> float:
	var g := ratio()
	var e: Dictionary = _spec.engine
	var r := rpm()
	if limiter > 0.0: limiter -= dt
	elif r > float(e.limiter_rpm): limiter = 0.05
	var th := 0.0 if limiter > 0.0 or shift_timer > 0.0 else throttle
	var friction := float(e.friction_nm[0]) + float(e.friction_nm[1]) * r
	if not _electric and r < float(e.idle_rpm) * 1.08:
		th = maxf(th, clampf((float(e.idle_rpm) * 1.08 - r) / 120.0, 0.0, 0.6))
	engine_torque = (full_torque(r) * (1.0 + boost * float(e.get("turbo", {}).get("gain", 0.0))) + friction) * th - friction
	if g == 0.0 or clutch <= 0.0:
		engine_w = maxf(0.0, engine_w + engine_torque / _ie * dt)
		return 0.0
	# clutch torque that would equalise both sides this substep, limited by capacity
	var w_in := _driven_speed() * g
	var i_wheels := _iw * (4.0 if _spec.drivetrain.layout == "awd" else 2.0) / (g * g)
	var cap := float(_spec.drivetrain.clutch_nm) * clutch
	# auto clutch: slip near idle so the engine neither stalls nor creeps away
	var bite := clampf((r - float(e.idle_rpm) * 0.92) / (float(e.idle_rpm) * 1.6), 0.0, 1.0)
	if absf(w_in) < idle_w() * 1.25: cap *= bite * maxf(throttle, 0.06)
	var need := ((engine_w - w_in) / dt + engine_torque / _ie) / (1.0 / _ie + 1.0 / i_wheels)
	var tc := clampf(need, -cap, cap)
	engine_w = maxf(0.0, engine_w + (engine_torque - tc) / _ie * dt)
	return tc * g * float(_spec.drivetrain.efficiency)

## Limited-slip split of axle torque across a left/right pair: equal share plus a locking term.
func diff_split(tq: float, wl: float, wr: float, dt: float) -> Vector2:
	var d: Dictionary = _spec.drivetrain.diff
	var lock := float(d.preload_nm) + absf(tq) * (float(d.power_lock) if tq * (wl + wr) >= 0.0 else float(d.coast_lock))
	var t := clampf((wl - wr) * _iw * 0.5 / dt, -lock, lock)
	return Vector2(tq * 0.5 - t, tq * 0.5 + t)
