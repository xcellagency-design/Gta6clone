class_name DriveCamera
extends Camera3D
## Player camera. Field of view is specified horizontally, because that is what sells speed and
## stays constant across aspect ratios; Godot's `fov` is vertical and is derived every frame.

const MODES := ["chase", "chase_far", "hood", "bumper", "cockpit", "orbit"]
const LABEL := {"chase": "Chase", "chase_far": "Chase, far", "hood": "Hood", "bumper": "Bumper", "cockpit": "Cockpit", "orbit": "Orbit"}
const CHASE := {"chase": {"dist": 4.9, "height": 1.62, "look": 0.98}, "chase_far": {"dist": 6.6, "height": 2.15, "look": 1.0}}
const MOUNT := {"hood": Vector3(0, 1.12, 0.55), "bumper": Vector3(0, 0.62, 2.25), "cockpit": Vector3(0.36, 1.02, -0.22)}
var car: VehicleController
var mode := "chase"
var hfov := 75.0
var orbit_yaw := 0.6
var orbit_pitch := 0.22
var orbit_dist := 6.0
var _yaw := 0.0
var _pos := Vector3.ZERO
var _vel := Vector3.ZERO
var _dist := 4.9
var _height := 0.0
var _shake := 0.0
var _t := 0.0
var _roll := 0.0
var _probe := SphereShape3D.new()
var _q := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; top_level = true; near = 0.08; far = 4000.0; keep_aspect = Camera3D.KEEP_HEIGHT
	_probe.radius = 0.24; _q.shape = _probe; _q.collision_mask = 1
	Events.vehicle_impact.connect(func(v: Node3D, j: float) -> void: if v == car: _shake = minf(1.0, _shake + j * 0.08))

static func vertical_fov(horizontal_deg: float, aspect: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(horizontal_deg) * 0.5) / aspect))

func attach(c: VehicleController) -> void: car = c; snap()

func snap() -> void:
	if car == null: return
	var t := car.global_transform; var f := t.basis.z; _yaw = atan2(f.x, f.z); _pos = t.origin; _vel = Vector3.ZERO; _height = t.origin.y; _dist = CHASE.chase.dist; _update(0.0)

func next_mode() -> void: set_mode(MODES[(MODES.find(mode) + 1) % (MODES.size() - 1)])
func set_mode(m: String) -> void:
	if m in MODES: mode = m
	Events.notify.emit("Camera: " + LABEL[mode], 1.2)

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("camera_next"): next_mode()
	if mode == "orbit":
		if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT: orbit_yaw -= e.relative.x * 0.006; orbit_pitch = clampf(orbit_pitch + e.relative.y * 0.004, -0.02, 1.2)
		if e is InputEventMouseButton and e.pressed: orbit_dist = clampf(orbit_dist * (0.92 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.08 if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else 1.0), 2.8, 14.0)

func _process(dt: float) -> void:
	if car: _update(minf(dt, 0.05))

func _update(dt: float) -> void:
	_t += dt
	var t := car.get_global_transform_interpolated() if is_inside_tree() and dt > 0.0 else car.global_transform
	var v := car.linear_velocity; var sp := absf(car.speed); var s01 := clampf(sp / 62.0, 0.0, 1.0)
	var base: float = Settings.get_value("fov"); var want: float = base + (Settings.get_value("fov_boost") * pow(s01, 0.8) if Settings.get_value("dynamic_fov") else 0.0)
	var look_back := Input.is_action_pressed("look_back")
	_shake = move_toward(_shake, 0.0, dt * 2.2)
	if mode == "orbit": _orbit(t)
	elif CHASE.has(mode): _chase(t, v, sp, s01, dt, look_back)
	else: _mounted(t, look_back); want = base + (want - base) * 0.6
	hfov = lerpf(hfov, want, 1.0 - exp(-dt * 3.5)) if dt > 0.0 else want
	fov = clampf(vertical_fov(hfov, get_viewport().get_visible_rect().size.aspect() if is_inside_tree() else 16.0 / 9.0), 20.0, 110.0)
	if Settings.get_value("camera_shake"):
		var a := _shake * 0.05 + (0.0015 * pow(s01, 2.0) if mode != "orbit" else 0.0)
		if a > 0.0001: rotate_object_local(Vector3.RIGHT, sin(_t * 47.0) * a * 0.5); rotate_object_local(Vector3.UP, sin(_t * 39.0 + 1.3) * a * 0.4)

func _chase(t: Transform3D, v: Vector3, sp: float, s01: float, dt: float, look_back: bool) -> void:
	var c: Dictionary = CHASE[mode]; var f := t.basis.z; var body_yaw := atan2(f.x, f.z)
	# aim between where the car points and where it is going, so a slide stays in frame
	var travel := body_yaw
	if car.speed > 5.0: travel = body_yaw + clampf(angle_difference(body_yaw, atan2(v.x, v.z)), -0.9, 0.9) * 0.55
	var rate := lerpf(4.2, 7.5, s01)
	_yaw = lerp_angle(_yaw, travel, 1.0 - exp(-dt * rate)) if dt > 0.0 else travel
	# critically damped spring on position: lags under power, closes under braking
	var k := 130.0; var damp := 2.0 * sqrt(k)
	if dt > 0.0:
		var n := maxi(1, ceili(dt / 0.008)); var h := dt / n
		for i in n: _vel += ((t.origin - _pos) * k - (_vel - v) * damp) * h; _pos += _vel * h
		_pos = t.origin + (_pos - t.origin).limit_length(0.9)
	else: _pos = t.origin
	_height = lerpf(_height, _pos.y, 1.0 - exp(-dt * 9.0)) if dt > 0.0 else t.origin.y  # filter kerbs and bumps
	var anchor := Vector3(_pos.x, _height, _pos.z); var yaw := _yaw + (PI if look_back else 0.0)
	var back := Vector3(-sin(yaw), 0, -cos(yaw)); var pitch_up := clampf(-f.y, -0.2, 0.2)
	var dist: float = c.dist + 0.55 * s01; var pivot := anchor + Vector3(0, c.look + 0.25, 0)
	var goal := anchor + back * dist + Vector3(0, float(c.height) + pitch_up * dist, 0)
	_dist = _clear(pivot, goal, dt)
	global_position = pivot + (goal - pivot) * _dist
	var ahead := Vector3(sin(yaw), 0, cos(yaw)) * lerpf(2.5, 7.0, s01)
	look_at(anchor + ahead + Vector3(0, c.look - pitch_up * 1.5, 0), Vector3.UP)
	_roll = lerpf(_roll, clampf(car.accel_local.x * 0.0016, -0.02, 0.02), 1.0 - exp(-dt * 5.0)); rotate_object_local(Vector3.BACK, _roll)

## Fraction of the boom that is unobstructed. Shortens at once, extends slowly.
func _clear(from: Vector3, to: Vector3, dt: float) -> float:
	_q.transform = Transform3D(Basis.IDENTITY, from); _q.motion = to - from
	var hit := get_world_3d().direct_space_state.cast_motion(_q); var frac := maxf(0.18, hit[0]) if hit.size() else 1.0
	return frac if frac < _dist or dt == 0.0 else minf(frac, _dist + dt * 0.9)

func _mounted(t: Transform3D, look_back: bool) -> void:
	var m: Vector3 = MOUNT[mode]; global_position = t * m; var b := t.basis.orthonormalized()
	global_basis = Basis(-b.x, b.y, -b.z) if not look_back else b

func _orbit(t: Transform3D) -> void:
	var c := t.origin + Vector3(0, 0.62, 0); var y := orbit_yaw + atan2(t.basis.z.x, t.basis.z.z)
	global_position = c + Vector3(sin(y) * cos(orbit_pitch), sin(orbit_pitch), cos(y) * cos(orbit_pitch)) * orbit_dist
	look_at(c, Vector3.UP)
