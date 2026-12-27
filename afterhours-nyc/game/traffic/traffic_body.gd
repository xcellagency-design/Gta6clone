class_name TrafficBody
extends RigidBody3D
## Physical stand-in for a traffic car close to a driven car. Until something hits it, it is
## carried along the car's path; the first contact turns it into an ordinary free body with the
## speed it had, so a collision exchanges momentum between two real masses.

signal struck(by: Node3D, speed: float)
var follow := true
var target := Transform3D.IDENTITY
var target_v := Vector3.ZERO

func _init() -> void:
	collision_layer = 4; collision_mask = 2; contact_monitor = true; max_contacts_reported = 4; can_sleep = false; gravity_scale = 0.0; continuous_cd = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; set_meta(&"surface", &"solid"); var m := PhysicsMaterial.new(); m.friction = 0.55; m.bounce = 0.05; physics_material_override = m
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM; center_of_mass = Vector3(0, 0.5, 0)

func shape_as(size: Vector3, kg: float) -> void:
	mass = kg
	for c in get_children(): remove_child(c); c.free()
	var lower := size.y * 0.42  # bonnet and boot, then a narrower cabin
	for q in [[Vector3(size.x, lower, size.z), Vector3(0, 0.22 + lower * 0.5, 0)], [Vector3(size.x * 0.82, size.y - 0.22 - lower, size.z * 0.5), Vector3(0, (size.y + 0.22 + lower) * 0.5, -size.z * 0.08)]]:
		var n := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = q[0]; n.shape = b; n.position = q[1]; add_child(n)
	# wheels only carry the car once it is loose
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]: var n := CollisionShape3D.new(); var b := SphereShape3D.new(); b.radius = 0.31; n.shape = b; n.position = Vector3(x * (size.x * 0.5 - 0.2), 0.32, z * size.z * 0.30); add_child(n)

func hold(t: Transform3D, v: Vector3) -> void:
	follow = true; gravity_scale = 0.0; collision_mask = 2; linear_damp = 0.0; angular_damp = 0.0; target = t; target_v = v; global_transform = t; linear_velocity = v; angular_velocity = Vector3.ZERO

func release() -> void:
	follow = false; gravity_scale = 1.0; collision_mask = 1 | 2 | 4; linear_damp = 0.25; angular_damp = 0.9

func _integrate_forces(st: PhysicsDirectBodyState3D) -> void:
	if not follow: return
	for i in st.get_contact_count():
		var o := st.get_contact_collider_object(i)
		if o is VehicleController:
			release(); struck.emit(o, (o.linear_velocity - target_v).length()); return
	var err := target.origin - st.transform.origin
	st.linear_velocity = target_v + err * minf(1.0 / st.step, 40.0) * 0.5 if err.length() < 1.5 else target_v
	var q := (target.basis * st.transform.basis.inverse()).get_rotation_quaternion(); if q.w < 0.0: q = -q
	st.angular_velocity = q.get_axis() * q.get_angle() * 40.0 if q.get_angle() > 0.0001 else Vector3.ZERO
