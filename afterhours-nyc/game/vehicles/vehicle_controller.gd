class_name VehicleController
extends RigidBody3D
## Custom vehicle on a Jolt rigid body: four suspension rays, combined-slip tyres with
## relaxation, a substepped drivetrain, and optional aids. Forward is +Z, right is -X.
##
## Inputs are plain fields so a player, an AI driver, a replay or a test can write them.

const SUBSTEPS := 6
const FL := 0
const FR := 1
const RL := 2
const RR := 3

class Wheel:
	var hard := Vector3.ZERO  # suspension top, body space
	var front := false
	var side := 1.0
	var contact := false
	var point := Vector3.ZERO
	var normal := Vector3.UP
	var surface: StringName = &"asphalt"
	var length := 0.3  # ray hit distance minus radius
	var compression := 0.0
	var load_n := 0.0
	var steer := 0.0
	var slip := 0.0  # longitudinal slip ratio state
	var angle := 0.0  # tan(slip angle) state
	var rho := 0.0  # combined demand, 1 = peak grip
	var fx := 0.0
	var fy := 0.0
	var spin := 0.0  # visual rotation
	var slide_speed := 0.0

@export var spec_id := "halloran_vesper"
@export var preset_id := "street"

var throttle := 0.0
var brake := 0.0
var steer := 0.0  # -1 left .. +1 right
var handbrake := 0.0
var auto_reverse := true  # hold brake at rest to reverse

var spec: Dictionary
var preset: Dictionary
var drive := Drivetrain.new()
var wheels: Array[Wheel] = []
var wetness := 0.0
var speed := 0.0  # signed forward m/s
var lateral_speed := 0.0
var steer_angle := 0.0
var accel_local := Vector3.ZERO
var abs_active := false
var tc_active := false
var on_ground := 0
var input_enabled := true

var _prev_vel := Vector3.ZERO
var _query := PhysicsRayQueryParameters3D.new()
var _air := 0.0
var _safe := Transform3D.IDENTITY
var _safe_timer := 0.0

func _ready() -> void:
	if spec.is_empty(): configure(VehicleSpec.load_spec(spec_id), VehicleSpec.load_preset(preset_id))
	_safe = global_transform

func configure(s: Dictionary, p: Dictionary) -> void:
	spec = s; preset = p
	mass = s.mass_kg
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(s.com[0], s.com[1], s.com[2])
	var b := Vector3(s.body_size[0], s.body_size[1], s.body_size[2])
	var k: Array = s.get("inertia_scale", [1, 1, 1])
	inertia = Vector3((b.y * b.y + b.z * b.z) * k[0], (b.x * b.x + b.z * b.z) * k[1], (b.x * b.x + b.y * b.y) * k[2]) * mass / 12.0
	can_sleep = false
	continuous_cd = true
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE; linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE; angular_damp = 0.05
	contact_monitor = true; max_contacts_reported = 6
	collision_layer = 2; collision_mask = 1 | 2 | 4  # 1 world, 2 driven cars, 4 traffic
	var pm := PhysicsMaterial.new(); pm.friction = 0.25; pm.bounce = 0.05
	physics_material_override = pm
	if get_node_or_null("Hull") == null:
		var c := CollisionShape3D.new(); c.name = "Hull"
		var h := ConvexPolygonShape3D.new()
		var x := b.x * 0.5; var z := b.z * 0.5
		var pts := PackedVector3Array()
		for sx in [-1.0, 1.0]:
			for q in s.hull if s.has("hull") else [[0.30, z * 0.98, 0.86], [0.60, z, 0.8], [0.82, z * 0.62, 0.92], [1.22, 0.05, 0.62], [1.24, -0.62, 0.62], [0.88, -z * 0.96, 0.82], [0.32, -z * 0.98, 0.86], [0.24, 0.0, 0.95], [0.62, 0.0, 1.0]]:
				pts.append(Vector3(sx * x * q[2], q[0], q[1]))
		h.points = pts; c.shape = h; add_child(c)
	wheels.clear()
	for i in 4:
		var w := Wheel.new()
		w.front = i < 2; w.side = 1.0 if i % 2 == 0 else -1.0
		var rest: float = s.suspension.rest_length
		w.hard = Vector3(w.side * (s.wheels.get("front_half_track", s.wheels.half_track) if w.front else s.wheels.half_track), s.wheels.radius + rest - _static_sag(w.front), s.wheels.front_z if w.front else s.wheels.rear_z)
		w.length = rest - _static_sag(w.front)
		wheels.append(w)
	drive.setup(s)
	_query.collision_mask = 1
	_query.exclude = [get_rid()]

func _static_sag(front: bool) -> float:
	var zf: float = spec.wheels.front_z; var zr: float = spec.wheels.rear_z; var zc: float = spec.com[2]
	var share := (zc - zr) / (zf - zr) if front else (zf - zc) / (zf - zr)
	return spec.mass_kg * 9.81 * share * 0.5 / float((spec.suspension.front if front else spec.suspension.rear).spring)

func place(t: Transform3D) -> void:
	global_transform = t
	linear_velocity = Vector3.ZERO; angular_velocity = Vector3.ZERO; _prev_vel = Vector3.ZERO
	drive.reset(); steer_angle = 0.0; _safe = t
	for w in wheels: w.slip = 0.0; w.angle = 0.0; w.fx = 0.0; w.fy = 0.0
	reset_physics_interpolation()

## Puts the car back on its wheels at the last place it was driving normally.
func recover() -> void:
	var f := _safe.basis.z; f.y = 0.0
	var t := Transform3D(Basis(Vector3.UP, atan2(f.x, f.z)), _safe.origin + Vector3.UP * 0.25)
	place(t)
	Events.vehicle_reset.emit(self)

var hit_point := Vector3.ZERO  # latest contact with something solid
var scrape := 0.0              # sliding speed along it, m/s; 0 when clear
var _hit_cool := 0.0
func _integrate_forces(st: PhysicsDirectBodyState3D) -> void:
	_hit_cool -= st.step; scrape = 0.0
	for i in st.get_contact_count():
		var o := st.get_contact_collider_object(i)
		if o == null or o.get_meta(&"surface", &"solid") != &"solid": continue
		var n := st.get_contact_local_normal(i); var v := st.get_contact_local_velocity_at_position(i); hit_point = st.get_contact_collider_position(i); scrape = maxf(scrape, (v - n * v.dot(n)).length())
	if _hit_cool > 0.0: return
	var j := 0.0
	for i in st.get_contact_count(): j += st.get_contact_impulse(i).length()
	if j / mass > 0.8: _hit_cool = 0.15; Events.vehicle_impact.emit(self, j / mass)  # strength as change of speed, m/s

func speed_kmh() -> float: return absf(speed) * 3.6
func max_steer() -> float: return deg_to_rad(float(preset.get("max_steer_deg", spec.steering.max_deg)))

func _physics_process(dt: float) -> void:
	var gt := global_transform
	var up := gt.basis.y; var fwd := gt.basis.z; var right := -gt.basis.x
	var vel := linear_velocity; var angv := angular_velocity
	var com_w := gt * center_of_mass
	speed = vel.dot(fwd); lateral_speed = vel.dot(right)
	accel_local = accel_local.lerp((vel - _prev_vel) / dt * gt.basis, 0.12); _prev_vel = vel
	var th := clampf(throttle, 0.0, 1.0) if input_enabled else 0.0
	var br := clampf(brake, 0.0, 1.0) if input_enabled else 1.0
	var hb := clampf(handbrake, 0.0, 1.0)
	# direction selection: brake pedal becomes throttle in reverse
	if auto_reverse and input_enabled:
		if drive.gear > 0 and br > 0.1 and th < 0.05 and speed < 0.6 and speed > -3.0: drive.request_gear(-1)
		elif drive.gear < 0 and th > 0.1 and speed > -0.6: drive.request_gear(1)
		if drive.gear < 0:
			var t := th
			th = br * clampf((12.0 + speed) / 2.0, 0.0, 1.0)  # governed to 43 km/h backwards
			br = t
	_steer(dt)
	var space := get_world_3d().direct_space_state
	var ss: Dictionary = spec.suspension; var radius: float = spec.wheels.radius; var rest: float = ss.rest_length
	on_ground = 0
	for w in wheels:
		var top := gt * w.hard
		_query.from = top + up * 0.25; _query.to = top - up * (rest + radius)
		var hit := space.intersect_ray(_query)
		var prev := w.compression
		if hit:
			w.contact = true; on_ground += 1
			w.point = hit.position; w.normal = hit.normal
			w.surface = hit.collider.get_meta(&"surface", &"asphalt")
			w.length = clampf(top.distance_to(hit.position) * signf((top - hit.position).dot(up)) - radius, 0.02, rest)
			w.compression = rest - w.length
		else:
			w.contact = false; w.length = minf(rest, w.length + 3.0 * dt); w.compression = rest - w.length; w.load_n = 0.0; w.rho = 0.0; w.slide_speed = 0.0
			w.fx = 0.0; w.fy = 0.0
		if w.contact:
			var a: Dictionary = ss.front if w.front else ss.rear
			# kerbs arrive as steps under a ray: limit how fast a wheel can be reported to move
			var cv := clampf((w.compression - prev) / dt, -2.2, 2.2)
			var f: float = a.spring * w.compression + cv * float(a.bump if cv > 0.0 else a.rebound)
			var over := w.compression - float(ss.travel)
			if over > 0.0: f += over * float(a.spring) * 6.0
			w.load_n = f
	for ax in 2:
		var l := wheels[ax * 2]; var r := wheels[ax * 2 + 1]
		var arb: float = (ss.front if ax == 0 else ss.rear).arb
		var t := (l.compression - r.compression) * arb
		if l.contact: l.load_n += t
		if r.contact: r.load_n -= t
	for w in wheels: w.load_n = clampf(w.load_n, 0.0, mass * 9.81 * 1.6)
	_tires(dt, th, br, hb, gt, up, vel, angv, com_w)
	# aero
	var v2 := vel.length_squared()
	if v2 > 1.0:
		apply_central_force(-vel.normalized() * 0.5 * 1.2 * float(spec.aero.cd_a) * v2)
		var q := 0.5 * 1.2 * speed * speed
		apply_force(-up * q * float(spec.aero.cl_front), fwd * float(spec.wheels.front_z))
		apply_force(-up * q * float(spec.aero.cl_rear), fwd * float(spec.wheels.rear_z))
	_stability(up, vel, angv)
	_track_safe(dt, up)

func _steer(dt: float) -> void:
	var v := absf(speed)
	var full := max_steer()
	# at speed, full stick asks for a little more than the front tyres can use
	var usable := atan(spec.wheels.front_z - spec.wheels.rear_z) if v < 1.0 else atan((float(spec.wheels.front_z) - float(spec.wheels.rear_z)) * 9.81 * 1.05 * float(preset.grip) / (v * v)) + deg_to_rad(float(spec.tires.front.peak_angle_deg)) * 1.15
	var lim := minf(full, usable)
	var target := clampf(steer, -1.0, 1.0) * lim
	var assist: float = preset.steer_assist
	if assist > 0.0 and v > 6.0 and speed > 0.0:
		# self-aligning help: turn the wheels toward where the car is actually going
		var beta := atan2(lateral_speed, v)
		if absf(beta) > 0.06: target += (beta - signf(beta) * 0.06) * assist * clampf((v - 6.0) / 8.0, 0.0, 1.0)
	target = clampf(target, -full, full)
	var rate: float = preset.steer_speed * (1.0 if v < 8.0 else 0.72)
	steer_angle = move_toward(steer_angle, target, rate * full * dt * (1.6 if signf(target) != signf(steer_angle) else 1.0))
	var wb: float = spec.wheels.front_z - spec.wheels.rear_z; var tr: float = spec.wheels.half_track
	var ack: float = spec.steering.ackermann
	for w in wheels:
		if not w.front: continue
		if absf(steer_angle) < 0.002: w.steer = steer_angle; continue
		var rad := wb / tan(steer_angle)  # positive = right turn; right wheel is side -1
		w.steer = lerpf(steer_angle, atan(wb / (rad + tr * w.side)), ack)

func _tires(dt: float, th: float, br: float, hb: float, gt: Transform3D, up: Vector3, vel: Vector3, angv: Vector3, com_w: Vector3) -> void:
	var ts: Dictionary = spec.tires; var radius: float = spec.wheels.radius; var iw: float = spec.wheels.inertia
	var grip: float = preset.grip; var layout: String = spec.drivetrain.layout
	var vx := PackedFloat64Array([0, 0, 0, 0]); var vy := PackedFloat64Array([0, 0, 0, 0]); var fmax := PackedFloat64Array([0, 0, 0, 0])
	var fd: Array[Vector3] = []; var rd: Array[Vector3] = []
	var driven_slip := 0.0
	for i in 4:
		var w := wheels[i]
		var f := gt.basis.z.rotated(up, -w.steer)
		var n := w.normal if w.contact else up
		f = (f - n * f.dot(n)).normalized(); var r := f.cross(n)
		fd.append(f); rd.append(r)
		if not w.contact: continue
		var pv := vel + angv.cross(w.point - com_w)
		vx[i] = pv.dot(f); vy[i] = pv.dot(r)
		var t: Dictionary = ts.front if w.front else ts.rear
		var g := grip * (1.0 if w.front else float(preset.get("rear_grip", 1.0))) * TireModel.surface_grip(w.surface, wetness)
		fmax[i] = TireModel.friction(t.mu, w.load_n, t.load_sensitivity) * g * w.load_n
		if (layout == "rwd" and not w.front) or (layout == "fwd" and w.front) or layout == "awd":
			driven_slip = maxf(driven_slip, absf(drive.wheel_w[i] * radius - vx[i]))
	drive.update(dt, th, speed, driven_slip)
	# traction control trims throttle once driven tyres pass their peak
	tc_active = false
	var tc: float = preset.tc
	if tc > 0.0 and th > 0.0:
		var worst := 0.0
		for i in 4:
			if (layout == "fwd" and i > 1) or (layout == "rwd" and i < 2): continue
			worst = maxf(worst, absf(wheels[i].slip) / float((ts.front if i < 2 else ts.rear).peak_slip))
		if worst > 1.0: th *= lerpf(1.0, clampf(1.0 - (worst - 1.0) * 1.4, 0.12, 1.0), tc); tc_active = true
	abs_active = false
	var bias: float = spec.brakes.front_bias; var h := dt / SUBSTEPS; var relax: float = ts.relaxation_m
	var ax := PackedFloat64Array([0, 0, 0, 0]); var ay := PackedFloat64Array([0, 0, 0, 0])
	var fall: float = preset.falloff_add
	for s in SUBSTEPS:
		var tq := drive.engine_step(h, th)
		var split := PackedFloat64Array([0, 0, 0, 0])
		var ff: float = 1.0 if layout == "fwd" else float(spec.drivetrain.front_split) if layout == "awd" else 0.0
		if ff > 0.0: var p := drive.diff_split(tq * ff, drive.wheel_w[0], drive.wheel_w[1], h); split[0] = p.x; split[1] = p.y
		if ff < 1.0: var p := drive.diff_split(tq * (1.0 - ff), drive.wheel_w[2], drive.wheel_w[3], h); split[2] = p.x; split[3] = p.y
		for i in 4:
			var w := wheels[i]; var t: Dictionary = ts.front if w.front else ts.rear
			var ww: float = drive.wheel_w[i]
			var fx := 0.0
			if w.contact:
				var va := absf(vx[i]); var den := 1.0 + h * va / relax
				# relaxation-length slip states: well behaved down to standstill
				w.slip = (w.slip + h * (ww * radius - vx[i]) / relax) / den
				w.angle = (w.angle + h * -vy[i] / relax) / den
				var ps: float = t.peak_slip; var pa := tan(deg_to_rad(float(t.peak_angle_deg)))
				var sx := w.slip / ps; var sy := w.angle / pa; var rho := sqrt(sx * sx + sy * sy)
				if rho > 6.0: w.slip *= 6.0 / rho; w.angle *= 6.0 / rho; sx *= 6.0 / rho; sy *= 6.0 / rho; rho = 6.0
				w.rho = rho
				if rho > 1e-6:
					var f := fmax[i] * TireModel.curve(rho, minf(1.0, float(t.falloff) + fall)) / rho
					fx = f * sx; ay[i] += f * sy / SUBSTEPS
			ax[i] += fx / SUBSTEPS
			var tb := br * float(spec.brakes.max_nm) * (bias if w.front else 1.0 - bias) * 0.5
			var aid: float = preset.abs
			if aid > 0.0 and tb > 0.0 and va_ok(vx[i]) and w.slip * signf(vx[i]) < -float(t.peak_slip) * 1.05:
				tb *= lerpf(1.0, 0.12, aid); abs_active = true
			if not w.front: tb += hb * float(spec.brakes.handbrake_nm) * 0.5
			tb += float(ts.rolling_resistance) * w.load_n * radius
			ww += (split[i] - fx * radius) / iw * h
			ww = move_toward(ww, 0.0, tb / iw * h)  # brakes can stop a wheel but never reverse it
			drive.wheel_w[i] = ww
	for i in 4:
		var w := wheels[i]
		w.spin = fposmod(w.spin + drive.wheel_w[i] * dt, TAU)
		w.fx = ax[i]; w.fy = ay[i]
		if not w.contact: continue
		w.slide_speed = Vector2(drive.wheel_w[i] * radius - vx[i], vy[i]).length()
		var drag := -vx[i] * TireModel.surface_drag(w.surface) * w.load_n * 0.09
		var force := w.normal * w.load_n + fd[i] * (ax[i] + drag) + rd[i] * ay[i]
		# tyre forces act a little above the ground to soften roll, as an arcade concession
		apply_force(force, w.point + up * 0.10 - global_position)

func va_ok(v: float) -> bool: return absf(v) > 2.0

func _stability(up: Vector3, vel: Vector3, angv: Vector3) -> void:
	var k: float = preset.stability
	if k <= 0.0 or on_ground < 3 or absf(speed) < 7.0 or handbrake > 0.1: return
	var wb: float = spec.wheels.front_z - spec.wheels.rear_z
	var cap := 9.81 * 1.05 * float(preset.grip) * lerpf(1.0, 0.72, wetness) / maxf(absf(speed), 1.0)
	var want := clampf(-speed * tan(steer_angle) / wb, -cap, cap)  # +Y yaw is a left turn
	var err := angv.dot(up) - want
	if absf(angv.dot(up)) > absf(want) or signf(want) != signf(angv.dot(up)):
		apply_torque(-up * clampf(err, -1.2, 1.2) * inertia.y * 4.0 * k)

func _track_safe(dt: float, up: Vector3) -> void:
	_safe_timer += dt
	if on_ground == 4 and up.y > 0.9 and _safe_timer > 1.0 and absf(lateral_speed) < 2.0:
		var paved := true
		for w in wheels: paved = paved and w.surface == &"asphalt"
		if paved: _safe = global_transform; _safe_timer = 0.0
