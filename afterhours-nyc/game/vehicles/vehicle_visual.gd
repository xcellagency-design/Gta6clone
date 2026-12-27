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
	"verdigris": {"name": "Verdigris pearl", "base": "#0e4a44", "pearl": "#3c8a5e", "flake": 0.6, "finish": 0.0},
	"silver": {"name": "Cold silver", "base": "#8b9196", "pearl": "#a6b0b8", "flake": 0.9, "finish": 0.0},
}
var car: VehicleController
var paint := ShaderMaterial.new()
var _tail: ShaderMaterial
var _rev: ShaderMaterial
var _head: ShaderMaterial
var _marker: ShaderMaterial
var _glass: ShaderMaterial
var _gauge: ShaderMaterial
var _disc: ShaderMaterial
var _heat := 0.0
var _wheels: Array[Node3D] = []
var _hubs: Array[Node3D] = []
var _steering: Node3D
var _steer_rest: Basis
var _beams: Array[SpotLight3D] = []
var _tail_light: OmniLight3D
var _glow := 0.0
var lights_on := false
var is_player := true

static func styles(spec: Dictionary) -> Dictionary: return spec.get("wheel_styles", WHEELS)

func setup(c: VehicleController, look: Dictionary, player := true) -> void:
	car = c; is_player = player
	var root: Node3D = (load(c.spec.mesh) as PackedScene).instantiate(); add_child(root)
	paint.shader = preload("res://game/shaders/paint.gdshader"); paint.set_shader_parameter("noise_tex", Materials.tex("noise"))
	_tail = _lens(0, Color(1.0, 0.03, 0.015), Color(0.30, 0.008, 0.008)); _rev = _lens(2, Color(0.95, 0.97, 1.0), Color(0.62, 0.62, 0.62)); _head = _lens(1, Color(1.0, 0.95, 0.88), Color(0.50, 0.53, 0.57)); _marker = _lens(2, Color(1.0, 0.36, 0.02), Color(0.62, 0.20, 0.01))
	_glass = Materials._shader("glass", {"noise_tex": Materials.tex("noise")}); _gauge = Materials._shader("gauge", {"map": Materials.tex(c.spec.get("gauge", {}).get("map", "pbr/gauge"))}); _disc = Materials._shader("disc")
	_skin(root)
	_steering = root.find_child("steering_wheel", true, false)
	if _steering: _steer_rest = _steering.basis
	var brake: PackedScene = load("res://assets/vehicles/brake.glb")
	for w in c.wheels:
		var hub := Node3D.new(); add_child(hub); _hubs.append(hub)
		var b: Node3D = brake.instantiate(); b.scale = Vector3.ONE * (c.spec.wheels.radius / 0.325 * (1.0 if c.spec.wheels.radius < 0.33 else 1.12)); hub.add_child(b); _skin(b)
		if w.side < 0: b.rotation.y = PI
		var spin := Node3D.new(); hub.add_child(spin); _wheels.append(spin)
	apply_look(look)
	# one lamp per car. The player's carries a dipped-beam pattern (projectors need shadows on)
	var s := SpotLight3D.new(); s.position = VehicleSpec.point(c.spec, "head_lamps"); s.rotation_degrees = Vector3(-6.0, 180.0, 0); s.spot_range = 110.0; s.spot_angle = 48.0; s.spot_angle_attenuation = 1.2; s.spot_attenuation = 2.0
	s.light_color = Color(1.0, 0.94, 0.86); s.light_energy = 2600.0 if player else 60.0; s.light_specular = 0.35; s.light_volumetric_fog_energy = 0.03; s.shadow_enabled = player; s.visible = false
	if player: s.light_projector = _dipped_beam()
	add_child(s); _beams.append(s)
	_tail_light = OmniLight3D.new(); _tail_light.position = VehicleSpec.point(c.spec, "tail_glow"); _tail_light.light_color = Color(1.0, 0.05, 0.03); _tail_light.omni_range = 6.0; _tail_light.light_specular = 0.0; _tail_light.omni_attenuation = 2.0; _tail_light.light_energy = 0.0; add_child(_tail_light)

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
			# light falls off with the square of distance, so like a real lens aim most of it far away:
			# a ray further below the cut-off meets the road sooner and needs less
			var near := minf(1.0, pow(0.055 / maxf(v + 0.02, 0.055), 1.25))
			var k := sqrt(lerpf(0.012, 0.25 + 0.75 * lobes, below) * near); img.set_pixel(x, y, Color(k, k, k))
	_beam_tex = ImageTexture.create_from_image(img); return _beam_tex

static func _lens(unit: int, c: Color, plastic: Color) -> ShaderMaterial: return Materials._shader("lens", {"unit": unit, "color": c, "plastic": plastic, "power": 0.0})

func _skin(n: Node) -> void:
	if n is MeshInstance3D:
		for i in n.mesh.get_surface_count():
			var m: Material = n.mesh.surface_get_material(i); var id: String = m.resource_name if m else ""
			var o: Material = null
			match id:
				"paint": o = paint
				"taillight": o = _tail
				"reverse": o = _rev
				"projector": o = _head
				"marker", "indicator": o = _marker
				"glass": o = _glass
				"gauge": o = _gauge
				"disc": o = _disc
				_: o = Materials.world("car_" + id)
			if o: n.set_surface_override_material(i, o)
		n.layers = 2  # the reflection probe looks at layer 1, so a car never mirrors itself
	for c in n.get_children(): _skin(c)

func apply_look(look: Dictionary) -> void:
	var p: Dictionary = PAINTS.get(look.get("paint", "bordeaux"), PAINTS.bordeaux)
	paint.set_shader_parameter("base_color", Color(p.base)); paint.set_shader_parameter("pearl_color", Color(p.pearl)); paint.set_shader_parameter("flake", p.flake); paint.set_shader_parameter("finish", p.finish); paint.set_shader_parameter("dirt", look.get("dirt", 0.10))
	var set_ := styles(car.spec); var id: String = look.get("wheel", ""); if not set_.has(id): id = set_.keys()[0]
	var scene: PackedScene = load("res://assets/vehicles/wheel_%s.glb" % id)
	var rim := StandardMaterial3D.new(); rim.albedo_color = Color(look.get("rim", "#8d9094")); rim.metallic = 0.85; rim.roughness = 0.3
	for i in _wheels.size():
		for c in _wheels[i].get_children(): c.free()
		var n: Node3D = scene.instantiate(); _wheels[i].add_child(n)
		if car.wheels[i].front and car.spec.wheels.has("front_width"): n.scale.x = car.spec.wheels.front_width / car.spec.wheels.width
		if car.wheels[i].side < 0: n.rotation.y = PI
		_skin(n)
		for m in n.find_children("*", "MeshInstance3D"):
			for s in m.mesh.get_surface_count():
				if m.mesh.surface_get_material(s) and m.mesh.surface_get_material(s).resource_name == "rim": m.set_surface_override_material(s, rim)

func set_lights(on: bool) -> void:
	lights_on = on
	for b in _beams: b.visible = on
	_head.set_shader_parameter("power", 9.0 if on else 0.0); _marker.set_shader_parameter("power", 0.55 if on else 0.0); _gauge.set_shader_parameter("power", 0.9 if on else 0.35)

func _physics_process(dt: float) -> void:
	if car == null: return
	for i in 4:
		var w := car.wheels[i]
		_hubs[i].transform = Transform3D(Basis(Vector3.UP, -w.steer), w.hard - Vector3(0, w.length, 0))
		_wheels[i].basis = Basis(Vector3.RIGHT, w.spin)
	if _steering: _steering.basis = _steer_rest * Basis(Vector3.BACK, car.steer_angle * 9.0)
	var braking := (car.brake if car.drive.gear >= 0 else car.throttle) > 0.05 or car.handbrake > 0.3 or not car.input_enabled
	_glow = move_toward(_glow, 1.0 if braking else 0.0, dt * 12.0)
	_tail.set_shader_parameter("power", (0.55 if lights_on else 0.0) + _glow * 3.6)
	_rev.set_shader_parameter("power", 4.0 if car.drive.gear < 0 else 0.0)
	_heat = clampf(_heat + dt * (car.brake * absf(car.speed) * 0.0065 - _heat * 0.16), 0.0, 1.0); _disc.set_shader_parameter("heat", _heat)
	if is_player: _gauge.set_shader_parameter("rpm", clampf(car.drive.rpm() / float(car.spec.get("gauge", {}).get("rpm", 8000)), 0.0, 1.0)); _gauge.set_shader_parameter("speed", clampf(absf(car.speed) * 2.23694 / float(car.spec.get("gauge", {}).get("mph", 160)), 0.0, 1.0)); _glass.set_shader_parameter("speed", absf(car.speed))
	_tail_light.light_energy = (0.05 if lights_on else 0.0) + _glow * 0.5
	_tail_light.visible = _tail_light.light_energy > 0.01
