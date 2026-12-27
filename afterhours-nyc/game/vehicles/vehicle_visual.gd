class_name VehicleVisual
extends Node3D
## Everything seen of a vehicle: body panels, wheels, lamps, paint. Reads the controller only.

const WHEELS := {"split5": "Split five", "mesh8": "Mesh eight", "solid6": "Solid six"}
const PAINTS := {
	"bordeaux": {"name": "Bordeaux pearl", "base": "#4a0a12", "pearl": "#7a1c3a", "flake": 0.5, "finish": 0.0},
	"graphite": {"name": "Graphite metallic", "base": "#2b2f34", "pearl": "#4a5058", "flake": 0.8, "finish": 0.0},
	"bone": {"name": "Bone white", "base": "#cfcabd", "pearl": "#e2dccb", "flake": 0.1, "finish": 0.0},
	"harbor": {"name": "Harbor blue", "base": "#12304f", "pearl": "#1f5b7a", "flake": 0.6, "finish": 0.0},
	"moss": {"name": "Moss satin", "base": "#2c3626", "pearl": "#424d33", "flake": 0.3, "finish": 0.5},
	"signal": {"name": "Signal orange", "base": "#a83a0c", "pearl": "#c2611c", "flake": 0.2, "finish": 0.0},
	"ink": {"name": "Ink matte", "base": "#121316", "pearl": "#1b1c22", "flake": 0.1, "finish": 1.0},
	"silver": {"name": "Cold silver", "base": "#8b9196", "pearl": "#a6b0b8", "flake": 0.9, "finish": 0.0},
}
var car: VehicleController
var paint := ShaderMaterial.new()
var _tail := StandardMaterial3D.new()
var _rev := StandardMaterial3D.new()
var _head := StandardMaterial3D.new()
var _wheels: Array[Node3D] = []
var _hubs: Array[Node3D] = []
var _steering: Node3D
var _steer_rest: Basis
var _beams: Array[SpotLight3D] = []
var _tail_light: OmniLight3D
var _glow := 0.0
var lights_on := false
var is_player := true

func setup(c: VehicleController, look: Dictionary, player := true) -> void:
	car = c; is_player = player
	var root: Node3D = (load(c.spec.mesh) as PackedScene).instantiate(); add_child(root)
	paint.shader = preload("res://game/shaders/paint.gdshader"); paint.set_shader_parameter("noise_tex", Materials.tex("noise"))
	for m: StandardMaterial3D in [_tail, _rev, _head]: m.roughness = 0.12; m.emission_enabled = true
	_tail.albedo_color = Color(0.20, 0.006, 0.006); _tail.emission = Color(1.0, 0.035, 0.02)
	_rev.albedo_color = Color(0.55, 0.55, 0.55); _rev.emission = Color(0.95, 0.97, 1.0)
	_head.albedo_color = Color(0.6, 0.62, 0.65); _head.emission = Color(1.0, 0.95, 0.88)
	_skin(root)
	_steering = root.find_child("steering_wheel", true, false)
	if _steering: _steer_rest = _steering.basis
	var brake: PackedScene = load("res://assets/vehicles/brake.glb")
	for w in c.wheels:
		var hub := Node3D.new(); add_child(hub); _hubs.append(hub)
		var b: Node3D = brake.instantiate(); hub.add_child(b); _skin(b)
		if w.side < 0: b.rotation.y = PI
		var spin := Node3D.new(); hub.add_child(spin); _wheels.append(spin)
	apply_look(look)
	# one lamp per car. The player's carries a dipped-beam pattern (projectors need shadows on)
	var s := SpotLight3D.new(); s.position = Vector3(0, 1.0, 2.3); s.rotation_degrees = Vector3(-6.0, 180.0, 0); s.spot_range = 95.0; s.spot_angle = 48.0; s.spot_angle_attenuation = 1.4; s.spot_attenuation = 0.5
	s.light_color = Color(1.0, 0.94, 0.86); s.light_energy = 58.0 if player else 9.0; s.light_specular = 0.35; s.light_volumetric_fog_energy = 0.35; s.shadow_enabled = player; s.visible = false
	if player: s.light_projector = _dipped_beam()
	add_child(s); _beams.append(s)
	_tail_light = OmniLight3D.new(); _tail_light.position = Vector3(0, 0.55, -2.95); _tail_light.light_color = Color(1.0, 0.05, 0.03); _tail_light.omni_range = 4.5; _tail_light.light_energy = 0.0; add_child(_tail_light)

## Dipped-beam pattern: bright below a soft cut-off just under the horizon, two lobes, faint above, so
## a pale car or wall ahead is not blown out by light meant for the road.
static var _beam_tex: ImageTexture
static func _dipped_beam() -> ImageTexture:
	if _beam_tex: return _beam_tex
	var n := 128; var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var u := (x + 0.5) / n * 2.0 - 1.0; var v := (y + 0.5) / n * 2.0 - 1.0  # v down
			var below := smoothstep(-0.10, 0.02, v); var lobes := maxf(exp(-pow((u - 0.17) / 0.34, 2.0)), exp(-pow((u + 0.17) / 0.34, 2.0)))
			var near := 1.0 - 0.75 * smoothstep(0.08, 0.7, v)  # ease off on the road right at the bumper
			var k := lerpf(0.05, 0.25 + 0.75 * lobes, below) * near; img.set_pixel(x, y, Color(k, k, k))
	_beam_tex = ImageTexture.create_from_image(img); return _beam_tex

func _skin(n: Node) -> void:
	if n is MeshInstance3D:
		for i in n.mesh.get_surface_count():
			var m: Material = n.mesh.surface_get_material(i); var id: String = m.resource_name if m else ""
			match id:
				"paint": n.set_surface_override_material(i, paint)
				"taillight": n.set_surface_override_material(i, _tail)
				"reverse": n.set_surface_override_material(i, _rev)
				"headlight": n.set_surface_override_material(i, _head)
				"glass":
					var g := StandardMaterial3D.new(); g.albedo_color = Color(0.02, 0.025, 0.028, 0.72); g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; g.roughness = 0.04; g.metallic_specular = 0.9; n.set_surface_override_material(i, g)
	for c in n.get_children(): _skin(c)

func apply_look(look: Dictionary) -> void:
	var p: Dictionary = PAINTS.get(look.get("paint", "bordeaux"), PAINTS.bordeaux)
	paint.set_shader_parameter("base_color", Color(p.base)); paint.set_shader_parameter("pearl_color", Color(p.pearl)); paint.set_shader_parameter("flake", p.flake); paint.set_shader_parameter("finish", p.finish); paint.set_shader_parameter("dirt", look.get("dirt", 0.10))
	var id: String = look.get("wheel", "split5"); if not WHEELS.has(id): id = "split5"
	var scene: PackedScene = load("res://assets/vehicles/wheel_%s.glb" % id)
	var rim := StandardMaterial3D.new(); rim.albedo_color = Color(look.get("rim", "#8d9094")); rim.metallic = 0.85; rim.roughness = 0.3
	for i in _wheels.size():
		for c in _wheels[i].get_children(): c.free()
		var n: Node3D = scene.instantiate(); _wheels[i].add_child(n)
		if car.wheels[i].side < 0: n.rotation.y = PI
		for m in n.find_children("*", "MeshInstance3D"):
			for s in m.mesh.get_surface_count():
				if m.mesh.surface_get_material(s) and m.mesh.surface_get_material(s).resource_name == "rim": m.set_surface_override_material(s, rim)

func set_lights(on: bool) -> void:
	lights_on = on
	for b in _beams: b.visible = on
	_head.emission_energy_multiplier = 5.0 if on else 0.0

func _physics_process(dt: float) -> void:
	if car == null: return
	for i in 4:
		var w := car.wheels[i]
		_hubs[i].transform = Transform3D(Basis(Vector3.UP, -w.steer), w.hard - Vector3(0, w.length, 0))
		_wheels[i].basis = Basis(Vector3.RIGHT, w.spin)
	if _steering: _steering.basis = _steer_rest * Basis(Vector3.BACK, car.steer_angle * 9.0)
	var braking := (car.brake if car.drive.gear >= 0 else car.throttle) > 0.05 or car.handbrake > 0.3 or not car.input_enabled
	_glow = move_toward(_glow, 1.0 if braking else 0.0, dt * 12.0)
	_tail.emission_energy_multiplier = (0.32 if lights_on else 0.0) + _glow * 3.2
	_rev.emission_energy_multiplier = 4.0 if car.drive.gear < 0 else 0.0
	_tail_light.light_energy = (0.05 if lights_on else 0.0) + _glow * 0.5
	_tail_light.visible = _tail_light.light_energy > 0.01
