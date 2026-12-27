class_name VehicleAudio
extends Node3D
## Engine, tyre, wind and impact sound for one vehicle, crossfaded from procedural loops.

## Recorded engine speeds per sound set; a spec picks its set with engine.sound.
const SETS := {"": [900, 1800, 3000, 4300, 5700, 7100], "v10": [1000, 2000, 3300, 4700, 6200, 7500, 8600]}
const DIR := "res://assets/audio/"
var car: VehicleController
var player := true
var _on: Array = []
var _off: Array = []
var _loops := {}
var _load := 0.0
var _gear := 1
var _one: Node
static var _streams := {}

static func stream(n: String, looped := false) -> AudioStreamWAV:
	if not _streams.has(n):
		var s: AudioStreamWAV = load(DIR + n + ".wav")
		if looped: s.loop_mode = AudioStreamWAV.LOOP_FORWARD; s.loop_begin = 0; s.loop_end = roundi(s.get_length() * s.mix_rate)
		_streams[n] = s
	return _streams[n]

func setup(c: VehicleController, is_player := true) -> void:
	car = c; player = is_player
	var step := 1 if player else 2
	var id: String = c.spec.engine.get("sound", ""); var rpms: Array = SETS[id]; var pre := id + "_" if id else ""
	for i in range(0, rpms.size(), step):
		_on.append([rpms[i], _play("engine_%son_%d" % [pre, rpms[i]])]); _off.append([rpms[i], _play("engine_%soff_%d" % [pre, rpms[i]])])
	for n in (["squeal", "road", "wind", "wet", "gravel"] if player else ["squeal"]): _loops[n] = _play(n)
	_one = _source(); add_child(_one)
	if player: Events.vehicle_impact.connect(_on_impact)

func _source() -> Node:
	if player: return AudioStreamPlayer.new()
	var p := AudioStreamPlayer3D.new(); p.unit_size = 7.0; p.max_distance = 140.0; p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP; return p

func _play(n: String) -> Node:
	var p := _source(); p.stream = stream(n, true); p.volume_db = -80.0; add_child(p); p.play(); return p

static func _vol(p: Node, linear: float) -> void: p.volume_db = linear_to_db(maxf(linear, 0.0001))

func _process(dt: float) -> void:
	if car == null: return
	var rpm := car.drive.rpm(); var th := car.throttle if car.drive.gear >= 0 else car.brake
	_load = move_toward(_load, 0.0 if car.drive.shifting() else th, dt * 9.0)
	var ev: float = Settings.get_value("engine_volume") * lerpf(0.34, 0.62, rpm / float(car.spec.engine.redline_rpm))
	if car.spec.engine.type == "electric": ev *= 0.12
	_blend(_on, rpm, ev * (0.25 + 0.75 * _load)); _blend(_off, rpm, ev * 0.75 * (1.0 - _load))
	var slip := 0.0; var grass := 0.0
	for w in car.wheels:
		if not w.contact: continue
		if w.surface == &"grass": grass += 0.25
		else: slip = maxf(slip, clampf((w.rho - 0.95) * 0.9, 0.0, 1.0) * clampf(w.slide_speed / 6.0, 0.0, 1.0))
	var v := absf(car.speed); var wet := car.wetness
	_vol(_loops.squeal, slip * 0.42 * (1.0 - 0.8 * wet)); _loops.squeal.pitch_scale = lerpf(0.85, 1.12, slip)
	if not player: return
	var g := float(car.on_ground) / 4.0
	_vol(_loops.road, clampf(v / 45.0, 0.0, 1.0) * 0.5 * g); _loops.road.pitch_scale = lerpf(0.7, 1.5, clampf(v / 60.0, 0.0, 1.0))
	_vol(_loops.wind, pow(clampf(v / 65.0, 0.0, 1.0), 1.8) * 0.65); _vol(_loops.wet, clampf(v / 35.0, 0.0, 1.0) * wet * 0.20 * g); _vol(_loops.gravel, grass * clampf(v / 14.0, 0.0, 1.0) * 0.5)
	if car.drive.gear != _gear: _gear = car.drive.gear; _shot("shift", 0.22, 1.0)

func _blend(set_: Array, rpm: float, vol: float) -> void:
	for i in set_.size():
		var r: float = set_[i][0]; var w := 0.0
		if (rpm <= r and i == 0) or (rpm >= r and i == set_.size() - 1): w = 1.0
		elif rpm > r and i < set_.size() - 1: w = 1.0 - (rpm - r) / (set_[i + 1][0] - r)
		elif rpm <= r and i > 0: w = 1.0 - (r - rpm) / (r - set_[i - 1][0])
		_vol(set_[i][1], sqrt(clampf(w, 0.0, 1.0)) * vol); set_[i][1].pitch_scale = clampf(rpm / r, 0.4, 2.2)

func _shot(n: String, vol: float, pitch: float) -> void: _one.stream = stream(n); _one.pitch_scale = pitch; _vol(_one, vol); _one.play()
func _on_impact(v: Node3D, j: float) -> void:
	if v == car: _shot("impact_heavy" if j > 5.0 else "impact_light", clampf(j / 12.0, 0.15, 1.0), randf_range(0.9, 1.1))
