extends TestSuite
## Physical behaviour of the vehicle model on an ideal plane, measured in simulation time.
## Writes one JSON fragment per case to $BENCH_OUT (default user://bench).

var car: VehicleController
var ground: StaticBody3D
var out := {}
const DT := 1.0 / 120.0
## What each car should do, written down from its design brief before the first run.
const WANT := {
	"halloran_vesper": {"t60": [4.8, 7.6], "qm": [13.0, 15.8], "trap": [92, 112], "top": [210, 275], "brake": [31, 42], "g_sim": [0.85, 1.10], "g": [0.95, 1.45]},
	"v10_prototype": {"t60": [2.8, 4.2], "qm": [10.4, 12.6], "trap": [116, 142], "top": [280, 345], "brake": [26, 36], "g_sim": [0.98, 1.30], "g": [1.05, 1.70]}}
var id := "halloran_vesper"
var want := {}

func make_ground(tilt_deg := 0.0) -> void:
	if ground: ground.queue_free()
	ground = StaticBody3D.new(); var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(4000, 2, 24000); c.shape = b; c.position.y = -1.0
	ground.add_child(c); ground.rotation.x = -deg_to_rad(tilt_deg); ground.set_meta(&"surface", &"asphalt"); add_child(ground)

func make_car(preset := "simulation", spec_mod := {}) -> void:
	if car: car.queue_free(); await ticks(2)
	car = VehicleController.new(); var s := VehicleSpec.load_spec(id)
	for k in spec_mod: s[k].merge(spec_mod[k], true)
	car.configure(s, VehicleSpec.load_preset(preset)); add_child(car); car.global_position = Vector3(0, 0.02, 0); car.place(car.global_transform)
	await ticks(120)

func launch_to(v: float, limit := 60.0) -> void:
	var t := 0.0
	while car.speed < v and t < limit:
		car.throttle = 1.0; car.brake = 0.0; car.steer = 0.0; await get_tree().physics_frame; t += DT

func run() -> void:
	make_ground()
	if args.size() and args[0] == "v10": id = "v10_prototype"; args = args.slice(1)
	want = WANT[id]
	var which := args if args.size() else PackedStringArray(["rest", "accel", "topspeed", "brake", "skidpad", "slalom", "drift", "suspension", "slope", "wall", "reverse", "layouts", "fps"])
	for w in which:
		print("- " + w); await call("case_" + w)
	var dir := OS.get_environment("BENCH_OUT")
	if dir:
		var f := FileAccess.open(dir.path_join("vehicle_%s%s.json" % ["v10_" if id == "v10_prototype" else "", "_".join(which)]), FileAccess.WRITE); f.store_string(JSON.stringify(out, " "))

func case_rest() -> void:
	await make_car()
	await ticks(240)
	var p := car.global_position
	await ticks(1200)
	between(car.global_position.distance_to(p), 0, 0.02, "drift over 10 s parked, m")
	between(car.global_position.y, -0.03, 0.03, "ride height error, m")
	check(car.on_ground == 4, "all wheels loaded")
	var total := 0.0
	for w in car.wheels: total += w.load_n
	between(total / (car.mass * 9.81), 0.98, 1.02, "sum of wheel loads / weight")

func case_accel() -> void:
	for preset in ["simulation", "street"]:
		await make_car(preset)
		var t := 0.0; var t60 := -1.0; var t100 := -1.0; var qm := -1.0; var trap := 0.0; var z0 := car.global_position.z; var trace := []
		while t < 25.0 and qm < 0.0:
			car.throttle = 1.0; await get_tree().physics_frame; t += DT
			var d := car.global_position.z - z0
			if t60 < 0 and car.speed >= 26.8224: t60 = t
			if t100 < 0 and car.speed >= 44.704: t100 = t
			if d >= 402.336: qm = t; trap = car.speed * 2.23694
			if int(t / DT) % 12 == 0: trace.append([snappedf(t, .001), snappedf(car.speed * 3.6, .01), snappedf(car.drive.rpm(), 1), car.drive.gear])
		out["accel_" + preset] = {"zero_to_60_s": t60, "zero_to_100mph_s": t100, "quarter_mile_s": qm, "trap_mph": trap, "trace": trace}
		between(t60, want.t60[0], want.t60[1], preset + " 0-60 mph, s"); between(qm, want.qm[0], want.qm[1], preset + " quarter mile, s"); between(trap, want.trap[0], want.trap[1], preset + " trap speed, mph")
		between(absf(car.global_position.x), 0, 1.0, preset + " lateral wander, m")

func case_topspeed() -> void:
	await make_car("street"); await launch_to(200.0, 55.0)
	out["top_speed_kmh"] = car.speed * 3.6
	between(car.speed * 3.6, want.top[0], want.top[1], "top speed after 55 s, km/h")
	# high-speed stability: a quarter-second steering jab must die out
	car.steer = 0.4; await ticks(30); car.steer = 0.0; var peak := 0.0
	for i in 480: await get_tree().physics_frame; car.throttle = 1.0; peak = maxf(peak, absf(car.angular_velocity.y))
	between(absf(car.angular_velocity.y), 0, 0.02, "yaw rate 4 s after jab, rad/s"); between(peak, 0.0, 0.6, "peak yaw rate, rad/s"); check(car.global_basis.y.y > 0.98, "still upright")

func stop_from(v: float) -> float:
	await launch_to(v); car.throttle = 0.0; car.auto_reverse = false; car.brake = 1.0; var z := car.global_position.z; var t := 0.0; var x := car.global_position.x
	while car.speed > 0.15 and t < 15.0: await get_tree().physics_frame; t += DT
	out["last_brake_drift"] = absf(car.global_position.x - x)
	return car.global_position.z - z

func case_brake() -> void:
	await make_car("street"); var dry: float = await stop_from(26.8224); out["brake_60_0_m"] = dry; between(dry, want.brake[0], want.brake[1], "street 60-0 mph, m"); between(out.last_brake_drift, 0, .5, "sideways drift, m")
	await make_car("simulation"); var lock: float = await stop_from(26.8224); out["brake_60_0_no_abs_m"] = lock; check(lock > dry, "locked wheels stop longer (%.1f m) than ABS (%.1f m)" % [lock, dry])
	await make_car("street"); car.wetness = 1.0; var wet: float = await stop_from(26.8224); out["brake_60_0_wet_m"] = wet; between(wet / dry, 1.2, 1.7, "wet / dry distance")

func case_skidpad() -> void:
	for preset in ["simulation", "street", "arcade"]:
		await make_car(preset); await launch_to(9.0); var best := 0.0; var r := 40.0; var target := 9.0; var t := 0.0
		# steer to hold a 40 m circle while speed ramps; peak sustained lateral g is the result
		var centre := car.global_position - car.global_basis.x * r; var hist := []
		while t < 34.0:
			target += DT * 0.42; var e := centre - car.global_position; e.y = 0; var err := e.length() - r
			var tangent := Vector3.UP.cross(e.normalized()); var head := car.global_basis.z.signed_angle_to(-tangent if car.global_basis.z.dot(-tangent) > 0 else tangent, Vector3.UP)
			car.steer = clampf((atan(2.57 / r) * 1.15 + err * 0.05 - head * 1.4) / maxf(0.08, minf(car.max_steer(), atan(2.57 * 10.3 / (car.speed * car.speed)) + 0.15)), -1, 1); car.throttle = clampf((target - car.speed) * 0.9 + 0.12, 0, 1)
			await get_tree().physics_frame; t += DT
			if absf(err) < 3.0: hist.append(car.speed * car.speed / e.length() / 9.81)
			if absf(err) > 9.0: break
		hist.sort(); best = hist[int(hist.size() * 0.97)] if hist.size() else 0.0; out["skidpad_g_" + preset] = best
		var lim: Array = want.g_sim if preset == "simulation" else want.g; between(best, lim[0], lim[1], preset + " peak lateral g on 40 m radius"); check(car.global_basis.y.y > 0.95, preset + " did not roll")

func case_slalom() -> void:
	await make_car("street"); await launch_to(17.0); var z0 := car.global_position.z; var t := 0.0; var worst := 0.0; var amp := 0.0
	while car.global_position.z - z0 < 220.0 and t < 25.0:
		var want := 2.2 * sin((car.global_position.z - z0 + 9.0) * PI / 21.0); var slope := (want - car.global_position.x) * 0.16; var yaw := atan2(car.global_basis.z.x, car.global_basis.z.z)
		car.steer = clampf(-(slope - yaw) * 3.2, -1, 1); car.throttle = clampf((17.0 - car.speed) * 0.5, 0, 1); await get_tree().physics_frame; t += DT; worst = maxf(worst, absf(car.global_position.x)); amp = maxf(amp, absf(car.lateral_speed))
	out["slalom_220m_s"] = t; between(t, 11.0, 18.0, "220 m slalom at 61 km/h, s"); between(worst, 1.0, 5.0, "widest excursion, m"); check(car.global_basis.y.y > 0.97, "upright")

func case_drift() -> void:
	await make_car("drift"); await launch_to(15.0); car.steer = 1.0; car.handbrake = 1.0; car.throttle = 0.0; var peak := 0.0
	for i in 60: await get_tree().physics_frame; peak = maxf(peak, absf(rad_to_deg(atan2(car.lateral_speed, car.speed))))
	car.handbrake = 0.0; car.steer = 0.0; car.throttle = 0.35
	for i in 90: await get_tree().physics_frame; peak = maxf(peak, absf(rad_to_deg(atan2(car.lateral_speed, absf(car.speed)))))
	out["drift_peak_angle_deg"] = peak; between(peak, 14, 80, "peak body slip after handbrake, deg")
	car.throttle = 0.2; await ticks(300); var beta := absf(rad_to_deg(atan2(car.lateral_speed, absf(car.speed)))); between(beta, 0, 4, "slip 2.5 s after hands-off recovery, deg"); check(car.speed > 3.0, "still rolling forwards (%.1f m/s)" % car.speed)

func case_suspension() -> void:
	await make_car("street"); car.global_position.y = 0.6; car.linear_velocity = Vector3.ZERO; var low := 1.0; var t := 0.0; var settled := -1.0
	while t < 4.0:
		await get_tree().physics_frame; t += DT; low = minf(low, car.global_position.y)
		if absf(car.linear_velocity.y) > 0.03: settled = t
	out["drop_settle_s"] = settled; between(settled, 0.3, 1.8, "settle time after 0.6 m drop, s"); between(low, -0.2, 0.0, "lowest body position, m")
	# 12 cm kerb at 50 km/h
	var k := StaticBody3D.new(); var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(30, 0.24, 3); c.shape = b; k.add_child(c); k.set_meta(&"surface", &"concrete"); add_child(k); k.global_position = Vector3(0, 0, car.global_position.z + 70); await launch_to(13.9); var top := 0.0
	for i in 1200:  # until 12 m past the kerb, however long the car takes
		if car.global_position.z > k.global_position.z + 12.0: break
		car.throttle = 0.2; await get_tree().physics_frame; top = maxf(top, car.global_position.y)
	check(car.global_position.z > k.global_position.z + 12.0 and car.global_basis.y.y > 0.99 and car.on_ground == 4, "drives over a 12 cm kerb and lands flat"); between(top, 0.05, 0.6, "peak height over kerb, m"); k.queue_free()

func case_slope() -> void:
	make_ground(9.0); await make_car("street"); car.global_transform = Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(9.0)), Vector3(0, 0.05, 0)); car.place(car.global_transform); car.auto_reverse = false; car.brake = 1.0; await ticks(240); var p := car.global_position; await ticks(600)
	between(car.global_position.distance_to(p), 0, 0.05, "creep on 9 degree slope with brakes, m"); car.brake = 0.0; car.throttle = 1.0; await ticks(480); check(car.speed > 8.0, "climbs a 16%% grade (%.1f m/s after 4 s)" % car.speed); make_ground()

func case_wall() -> void:
	await make_car("street"); var w := StaticBody3D.new(); var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(60, 8, 2); c.shape = b; w.add_child(c); add_child(w); w.global_position = Vector3(0, 4, 160); await launch_to(33.0); var maxz := 0.0; var mv := 0.0
	var hit := -1
	for i in 900:  # hold 33 m/s up to the wall, then keep the throttle down
		car.throttle = 1.0 if hit >= 0 else clampf((33.0 - car.speed) * 0.5, 0.0, 1.0); await get_tree().physics_frame; maxz = maxf(maxz, car.global_position.z)
		if hit < 0 and maxz > 155.5: hit = i
		if hit >= 0 and i > hit + 90: mv = maxf(mv, car.linear_velocity.length())
	check(hit >= 0, "reaches the wall"); check(maxz + car.spec.body_size[2] * 0.49 < 159.6, "wall at 119 km/h is not penetrated (nose stopped at %.2f of 159)" % (maxz + car.spec.body_size[2] * 0.49)); check(car.global_position.is_finite() and mv < 20.0, "no velocity explosion (max %.1f m/s afterwards)" % mv); w.queue_free()

func case_reverse() -> void:
	await make_car("street"); car.brake = 1.0; await ticks(480); check(car.drive.gear == -1, "holding brake at rest engages reverse"); between(car.speed, -16, -4, "reverse speed after 4 s, m/s"); car.brake = 0.0; car.throttle = 1.0; await ticks(600); check(car.drive.gear > 0 and car.speed > 5.0, "throttle returns to forward drive")

func case_layouts() -> void:
	for l in ["fwd", "awd"]:
		await make_car("street", {"drivetrain": {"layout": l, "front_split": 0.4}}); var t := 0.0
		while car.speed < 26.8 and t < 15.0: car.throttle = 1.0; await get_tree().physics_frame; t += DT
		out["zero_to_60_" + l] = t; between(t, 4.3, 9.0, l + " 0-60 mph, s")
	await make_car("street", {"engine": {"type": "electric", "idle_rpm": 0, "redline_rpm": 15500, "limiter_rpm": 16000, "torque_curve": [[0, 330], [6000, 330], [9000, 220], [16000, 120]], "friction_nm": [4, 0.001]}, "drivetrain": {"gears": [2.3]}}); var t := 0.0
	while car.speed < 26.8 and t < 15.0: car.throttle = 1.0; await get_tree().physics_frame; t += DT
	out["zero_to_60_electric"] = t; between(t, 3.5, 9.0, "single-speed electric 0-60 mph, s")

func case_fps() -> void:
	## Same scripted inputs; compare the end state printed by runs at different --fixed-fps.
	await make_car("street"); var n := 0
	while n < 1200: car.throttle = 1.0 if n < 700 else 0.3; car.steer = 0.5 * sin(n * 0.012) if n > 200 else 0.0; car.brake = 1.0 if n > 1050 else 0.0; await get_tree().physics_frame; n += 1
	out["fps_end"] = [car.global_position.x, car.global_position.z, car.speed]; print("  END %.4f %.4f %.4f" % [car.global_position.x, car.global_position.z, car.speed])
