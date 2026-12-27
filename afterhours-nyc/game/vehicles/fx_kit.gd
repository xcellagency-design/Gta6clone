class_name FxKit
extends RefCounted
## Shared builders for GPU particle systems.

static func curve(points: Array) -> CurveTexture:
	var c := Curve.new(); c.max_value = 8.0
	for p in points: c.add_point(Vector2(p[0], p[1]))
	var t := CurveTexture.new(); t.curve = c; return t

static func ramp(points: Array) -> GradientTexture1D:
	var g := Gradient.new(); var o := PackedFloat32Array(); var c := PackedColorArray()
	for p in points: o.append(p[0]); c.append(p[1])
	g.offsets = o; g.colors = c; var t := GradientTexture1D.new(); t.gradient = g; return t

static func system(n: int, life: float, mesh: Mesh, p: ParticleProcessMaterial, reach := 14.0) -> GPUParticles3D:
	var g := GPUParticles3D.new(); g.amount = n; g.lifetime = life; g.local_coords = false; g.process_material = p; g.draw_pass_1 = mesh; g.emitting = false; g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.visibility_aabb = AABB(Vector3(-reach, -4, -reach), Vector3(reach * 2, reach, reach * 2)); g.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; return g

## Lit flipbook smoke. `size`: metres at birth and death.
static func puff(n: int, life: float, tint: Color, size: Vector2, speed: Vector2, rise: float, spread := 40.0, soft := 0.6) -> GPUParticles3D:
	var p := ParticleProcessMaterial.new(); p.direction = Vector3.UP; p.spread = spread; p.initial_velocity_min = speed.x; p.initial_velocity_max = speed.y; p.gravity = Vector3(0, rise, 0); p.damping_min = 1.2; p.damping_max = 2.6; p.angle_min = -180.0; p.angle_max = 180.0; p.angular_velocity_min = -22.0; p.angular_velocity_max = 22.0
	p.anim_speed_min = 1.0; p.anim_speed_max = 1.0; p.scale_min = 0.75; p.scale_max = 1.3; p.scale_curve = curve([[0.0, size.x], [0.35, lerpf(size.x, size.y, 0.6)], [1.0, size.y]]); p.color_ramp = ramp([[0.0, Color(1, 1, 1, 0.0)], [0.08, Color.WHITE], [0.45, Color(1, 1, 1, 0.55)], [1.0, Color(1, 1, 1, 0.0)]])
	p.turbulence_enabled = true; p.turbulence_noise_strength = 0.7; p.turbulence_noise_scale = 3.0; p.turbulence_influence_min = 0.04; p.turbulence_influence_max = 0.12
	var q := QuadMesh.new(); q.size = Vector2.ONE; q.material = Materials._shader("puff", {"sheet": Materials.tex("pbr/puff"), "tint": tint, "soft": soft}); return system(n, life, q, p)

static func sparks(n: int, life: float) -> GPUParticles3D:
	var p := ParticleProcessMaterial.new(); p.direction = Vector3(0, 0.6, 0); p.spread = 75.0; p.initial_velocity_min = 2.0; p.initial_velocity_max = 9.0; p.gravity = Vector3(0, -9.8, 0); p.damping_min = 0.5; p.damping_max = 2.0; p.scale_min = 0.5; p.scale_max = 1.3; p.particle_flag_align_y = true; p.inherit_velocity_ratio = 0.35; p.color_ramp = ramp([[0.0, Color.WHITE], [0.4, Color(1, 1, 1, 0.8)], [1.0, Color(1, 1, 1, 0.0)]])
	p.collision_mode = ParticleProcessMaterial.COLLISION_DISABLED
	var q := QuadMesh.new(); q.size = Vector2(0.016, 0.20); q.material = Materials._shader("spark"); return system(n, life, q, p)

static func ribbon(mode: int, width: float, seconds: float, mat: ShaderMaterial, flat: bool) -> Trail3D:
	var t := Trail3D.new(); t.width = width; t.limit_mode = Trail3D.LIMIT_MODE_LIFETIME; t.lifetime = seconds; t.mesh_alignment = Trail3D.MESH_ALIGNMENT_LOCAL if flat else Trail3D.MESH_ALIGNMENT_BILLBOARD
	t.material_mode = Trail3D.MATERIAL_MODE_CUSTOM; t.material = mat; mat.set_shader_parameter("mode", mode); t.min_section_length = 0.3; t.custom_aabb = AABB(Vector3(-60, -20, -60), Vector3(120, 40, 120)); t.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var g := Gradient.new(); g.set_color(0, Color.WHITE); g.set_color(1, Color(1, 1, 1, 0)); t.color_gradient = g; return t
