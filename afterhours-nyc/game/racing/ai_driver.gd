class_name AiDriver
extends Node
## Drives a real VehicleController along a RaceLine using only its throttle, brake and steering,
## so opponents obey the same physics as the player.

var car: VehicleController
var line: RaceLine
var index := 0
var skill := 0.95
var lane := 0.0  # sideways preference on the grid, fades out
var active := false
var others: Array = []
var recoveries := 0
var _stuck := 0.0
var _side := 0.0
var _reverse := 0.0

func _physics_process(dt: float) -> void:
	if car == null or line == null: return
	if not active: car.throttle = 0.0; car.brake = 0.6; car.steer = 0.0; return
	var p := Vector2(car.global_position.x, car.global_position.z); index = line.closest(p, index)
	var v := maxf(car.speed, 0.0); var f := Vector2(car.global_transform.basis.z.x, car.global_transform.basis.z.z).normalized()
	var look := clampf(4.5 + v * 0.42, 6.0, 26.0); var ti := line.ahead(index, look); var d := line.dir(ti)
	lane = move_toward(lane, 0.0, dt * 0.25)
	var tr := (lane + _avoid(p, f, v, dt)); var room := maxf(0.0, line.width[ti] * 0.5 - 1.5)
	var target := line.pts[ti] + Vector2(-d.y, d.x) * clampf(tr, -room, room)
	var to := target - p; var fwd := to.dot(f); var right := to.dot(Vector2(-f.y, f.x))
	# pure pursuit, plus a little yaw damping
	var curv := 2.0 * right / maxf(to.length_squared(), 4.0); var wb: float = car.spec.wheels.front_z - car.spec.wheels.rear_z
	var steer_ang := atan(curv * wb) * (1.0 + v * v / 1900.0)
	car.steer = clampf(steer_ang / car.max_steer() * (1.0 + v * 0.028) + car.angular_velocity.y * 0.03, -1.0, 1.0)
	if fwd < 0.0: car.steer = signf(right) if right != 0.0 else 1.0
	var want := INF
	for o in [0.0, v * 0.12, v * 0.30]: want = minf(want, line.speed[line.ahead(index, o)])
	want *= skill * sqrt(TireModel.surface_grip(&"asphalt", car.wetness))  # corner and braking speeds go with the root of grip
	want = minf(want, 9.0) if fwd < 0.0 or absf(right) > look * 0.8 else want
	want = minf(want, _follow_speed(p, f, v))
	var err := want - v
	car.throttle = clampf(err * 0.45 + 0.12, 0.0, 1.0) if err > -0.6 else 0.0; car.brake = clampf(-err * 0.22, 0.0, 1.0) if err < -0.6 else 0.0
	if not line.closed and index >= line.pts.size() - 3: car.throttle = 0.0; car.brake = 0.7
	_unstick(dt, v, want, p, right)

## Drift sideways round a slower car ahead.
func _avoid(p: Vector2, f: Vector2, v: float, dt: float) -> float:
	var aim := 0.0; var r := Vector2(-f.y, f.x)
	for o: VehicleController in others:
		if o == car or not is_instance_valid(o): continue
		var q := Vector2(o.global_position.x, o.global_position.z) - p; var along := q.dot(f); var side := q.dot(r)
		if along > -3.0 and along < 8.0 + v * 0.7 and absf(side) < 2.6: aim = (-1.0 if side >= 0.0 else 1.0) * 2.7
	_side = move_toward(_side, aim, dt * 3.0); return _side

func _follow_speed(p: Vector2, f: Vector2, v: float) -> float:
	var lim := INF
	for o: VehicleController in others:
		if o == car or not is_instance_valid(o): continue
		var q := Vector2(o.global_position.x, o.global_position.z) - p; var along := q.dot(f); var side := absf(q.dot(Vector2(-f.y, f.x)))
		if along > 0.0 and side < 1.7: lim = minf(lim, maxf(0.0, o.speed) + maxf(0.0, along - 5.5) * 1.1)
	return lim

func _unstick(dt: float, v: float, want: float, p: Vector2, right: float) -> void:
	if _reverse > 0.0:
		_reverse -= dt; car.throttle = 0.0; car.brake = 1.0; car.steer = -signf(right)
		return
	_stuck = _stuck + dt if v < 1.2 and want > 3.0 else maxf(0.0, _stuck - dt * 2.0)
	var lost := p.distance_to(line.pts[index]) > 22.0 or car.global_transform.basis.y.y < 0.3
	if _stuck > 6.0 or (lost and _stuck > 1.5): _respawn()
	elif _stuck > 1.6 and _stuck < 1.6 + dt * 1.5: _reverse = 1.3

func _respawn() -> void:
	recoveries += 1; _stuck = 0.0; var q := line.pts[index]; var d := line.dir(index)
	for o: VehicleController in others:
		if o != car and is_instance_valid(o) and Vector2(o.global_position.x, o.global_position.z).distance_to(q) < 6.0: return
	var hit := car.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(q.x, 200, q.y), Vector3(q.x, -100, q.y), 1))
	car.place(Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)), Vector3(q.x, (hit.position.y if hit else 0.0) + 0.05, q.y)))
