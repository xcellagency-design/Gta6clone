extends TestSuite
## The real driving scene, headless. "controls" sends keyboard events through the input map;
## "race <id> [laps]" drives every car, the player's included, from the grid to the flag.

func run() -> void:
	match args[0] if args.size() else "controls":
		"controls": await _controls()
		"cost": await _cost()
		"race": await _race(args[1], int(args[2]) if args.size() > 2 and args[2].is_valid_int() else 0, "v10_prototype" if "v10" in args else "")

func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = down; Input.parse_input_event(e)

func _open(area: String, activity: String, sky := "after_rain") -> Drive:
	Session.area = area; Session.activity = activity; Session.weather = sky
	var d: Drive = load(Session.SCENE).instantiate(); add_child(d); return d

func _controls() -> void:
	Settings.set_value("traffic", 0)  # the keys are held blindly: other cars have their own suite
	var d := _open("valley_stream", "free"); var c := d.player; await ticks(120)
	check(c.on_ground == 4 and absf(c.speed) < 0.1, "car rests on North Central Avenue"); check(d.streamer.graph.nearest(Vector2(c.global_position.x, c.global_position.z)).edge.street == "North Central Avenue", "spawn street")
	var p0 := c.global_position; var f0 := c.global_basis.z
	_key(KEY_W, true); await ticks(840); between(c.speed * 2.23694, 50, 75, "W for 7 s, wet road, mph"); check(c.drive.gear >= 2, "gearbox shifted up to %d" % c.drive.gear)
	check((c.global_position - p0).dot(f0) > 60.0, "moved forward %.0f m" % (c.global_position - p0).dot(f0)); _key(KEY_W, false)
	_key(KEY_S, true); await ticks(420); _key(KEY_S, false); check(c.speed < 1.0, "S stops the car"); await ticks(60)
	_key(KEY_W, true); await ticks(200); var h := c.global_basis.z; _key(KEY_D, true); await ticks(90); var turn := h.signed_angle_to(c.global_basis.z, Vector3.UP); _key(KEY_D, false); _key(KEY_W, false); check(turn < -0.1, "D turns right (%.0f deg)" % rad_to_deg(-turn))
	await ticks(150); h = c.global_basis.z; _key(KEY_A, true); await ticks(110); turn = h.signed_angle_to(c.global_basis.z, Vector3.UP); _key(KEY_A, false); check(turn > 0.1, "A turns left (%.0f deg)" % rad_to_deg(turn))
	_key(KEY_S, true); await ticks(700); check(c.speed < -1.0, "holding S reverses at %.1f m/s" % c.speed); _key(KEY_S, false); await ticks(30)
	# reset puts an overturned car back on its wheels
	c.global_transform = Transform3D(Basis(Vector3.FORWARD, PI), c.global_position + Vector3.UP * 1.5); await ticks(120); check(c.global_basis.y.y < 0.3, "car is upside down")
	_key(KEY_R, true); await ticks(3); _key(KEY_R, false); await ticks(120); check(c.global_basis.y.y > 0.95 and c.on_ground == 4, "R rights the car")
	c.global_position += Vector3.DOWN * 40.0; await ticks(90); check(c.global_position.y > d.streamer.ground_height(c.global_position.x, c.global_position.z) - 1.0, "a car below the world is recovered")
	var g := c.drive.auto; _key(KEY_G, true); await ticks(2); _key(KEY_G, false); await ticks(2); check(c.drive.auto != g, "G toggles the gearbox")

## CPU time per 120 Hz tick for the whole headless scene, by number of driven cars.
func _cost() -> void:
	Engine.max_fps = 0; var d := _open("valley_stream", "free"); d.input.enabled = false; d.input.car = null; await ticks(120); var csv := "cars,us_per_tick\n"; var base := 0.0
	for n in [1, 2, 4, 8]:
		while d.rivals.size() < n - 1: var i := d.rivals.size() + 1; var t := d.free_spawn(); t.origin -= t.basis.z * 7.0 * i; d.rivals.append(d.spawn(t, VehicleSpec.load_spec("halloran_vesper"), "street"))
		await ticks(60); var cars: Array = [d.player] + d.rivals
		for c in cars: c.throttle = 0.35
		var t0 := Time.get_ticks_usec(); await ticks(960); var us := (Time.get_ticks_usec() - t0) / 960.0; csv += "%d,%.0f\n" % [n, us]; if n == 1: base = us
		print("  RACE cost with %d cars: %.2f ms per tick" % [n, us / 1000.0])
		for c in cars: c.throttle = 0.0; c.recover()
		if n == 8: check(us < 8333.0, "eight cars fit in one 120 Hz tick on this CPU (%.0f us)" % us)
	var out := OS.get_environment("BENCH_OUT")
	if out: var f := FileAccess.open(out.path_join("physics_cost.csv"), FileAccess.WRITE); if f: f.store_string(csv)

func _race(id: String, laps: int, car := "") -> void:
	var def: Dictionary = Session.races().filter(func(r): return r.id == id)[0]; Session.store.data = SaveStore.fresh(); var cash: int = Session.store.data.cash
	if car: Session.store.data.car = car
	var d := _open(def.area, id, def.get("sky", "after_rain")); var r := d.race; if not check(r != null, "race loads"): return
	if laps: r.laps = laps
	if car: check(r.entrants.all(func(e): return e.car.spec.id == car), "everyone drives the %s" % car)
	check(r.entrants.size() == def.opponents.size() + 1, "%d cars on the grid" % r.entrants.size()); d.input.enabled = false; d.input.car = null
	var ai := AiDriver.new(); ai.car = d.player; ai.line = r.line; ai.index = r.entrants[0].index; ai.skill = 0.96; ai.others = r.entrants.map(func(e): return e.car); add_child(ai)
	var got := []; r.finished.connect(func(x: Dictionary) -> void: got.append(x))
	await ticks(240); var crept := 0.0
	for e in r.entrants: crept = maxf(crept, absf(e.car.speed))
	check(r.entrants[0].place == r.entrants.size(), "player starts last and is shown last (%d)" % r.entrants[0].place)
	check(r.state == Race.GRID and crept < 0.2, "cars hold on the grid")
	var t := 0; var top := 0.0; var low := INF
	while got.is_empty() and t < 120 * 330:
		if r.state == Race.RUNNING: ai.active = true
		# the simulation runs faster than real time here, so load ahead explicitly
		if t % 120 == 0: d.streamer.set_focus(d.player.global_position, Vector3.ZERO); d.streamer.load_now(260.0)
		var g0 := r.entrants[0].gate; var rc := ai.recoveries
		await ticks(1); t += 1; top = maxf(top, d.player.speed); low = minf(low, d.player.global_position.y - d.streamer.ground_height(d.player.global_position.x, d.player.global_position.z))
		if OS.has_environment("TRACE"):
			var e := r.entrants[0]; var pp := d.player.global_position
			if e.gate != g0: print("  trace t=%.1f gate %d v=%.0f" % [t / 120.0, e.gate, d.player.speed * 3.6])
			if ai.recoveries != rc or t % 240 == 0: print("  trace t=%.1f pos (%.0f,%.0f) line %d/%d off %.1f v=%.0f want=%.0f thr %.1f br %.1f gate %d at %s resp %d" % [t / 120.0, pp.x, pp.z, ai.index, r.line.pts.size(), Vector2(pp.x, pp.z).distance_to(r.line.pts[ai.index]), d.player.speed * 3.6, r.line.speed[ai.index] * 3.6, d.player.throttle, d.player.brake, e.gate, r.gates[e.gate][0].round(), ai.recoveries])
	check(got.size() == 1, "race finishes")
	if got.is_empty(): print("  stuck at gate %d/%d lap %d pos %s" % [r.entrants[0].gate, r.gates.size(), r.entrants[0].lap, d.player.global_position]); return
	var x: Dictionary = got[0]; var rec := ai.recoveries
	for e in r.entrants: if e.ai: rec += e.ai.recoveries
	print("  RACE %s: %.0f m x %d, player %.1f s, place %d of %d, average %.0f km/h, top %.0f km/h, respawns %d, standings %s" % [id, r.line.length, r.laps, x.time, x.place, x.of, r.line.length * r.laps / x.time * 3.6, top * 3.6, rec, x.standings.map(func(q): return q[1])])
	check(x.place >= 1 and x.place <= x.of, "placed %d" % x.place); check(low > -0.6, "never fell through the ground (%.2f m)" % low); check(rec <= 1, "cars get round without respawning (%d)" % rec)
	check(Session.store.data.best.has(id) and Session.store.data.cash == cash + x.prize, "result and prize $%d recorded" % x.prize); await ticks(60); check(d.player.speed < top, "car is brought to a stop after the flag")
