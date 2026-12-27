class_name StreetLights
extends Node3D
## A fixed pool of real lights that always sits on the lamps nearest the camera. Lamps further
## away are represented by emissive heads and additive ground pools (see pool.gdshader).

const LED := Color(1.0, 0.86, 0.70)
const SODIUM := Color(1.0, 0.62, 0.30)
var streamer: WorldStreamer
var count := 20
var shadows := 2
var _pool: Array[SpotLight3D] = []
var _lamps := {}  # cell -> Array of [Vector3, Color]
var _timer := 0.0

func setup(s: WorldStreamer, n: int, shadowed: int) -> void:
	streamer = s; count = n; shadows = shadowed
	s.cell_ready.connect(_on_cell); s.cell_unloaded.connect(func(k: Vector2i) -> void: _lamps.erase(k))
	for i in count:
		var l := SpotLight3D.new(); l.spot_range = 30.0; l.spot_angle = 70.0; l.spot_angle_attenuation = 0.55; l.spot_attenuation = 2.0; l.light_size = 0.12; l.light_specular = 0.7
		l.rotation.x = -PI / 2; l.visible = false; l.shadow_enabled = i < shadows; l.shadow_blur = 1.4; l.light_volumetric_fog_energy = 0.5
		l.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(l); _pool.append(l)

func _on_cell(k: Vector2i) -> void:
	var c: WorldStreamer.Cell = streamer.cells[k]; var out := []
	for kind in PropLibrary.HEAD:
		var rows: PackedFloat32Array = c.data.props.get(kind, PackedFloat32Array())
		for i in range(0, rows.size(), 6):
			var p: Vector3 = Vector3(k.x * streamer.cell_size + rows[i], rows[i + 1], k.y * streamer.cell_size + rows[i + 2]) + Basis(Vector3.UP, rows[i + 3]) * (PropLibrary.HEAD[kind] as Vector3)
			out.append([p, SODIUM if absi(hash(Vector2i(p.x, p.z))) % 10 < 3 else LED])
	_lamps[k] = out

func update(cam: Vector3, forward: Vector3, night: float, dt: float) -> void:
	_timer -= dt
	if _timer > 0.0: return
	_timer = 0.15
	if night < 0.05:
		for l in _pool: l.visible = false
		return
	var near := []; var aim := cam + forward * 26.0
	for k in _lamps:
		for q in _lamps[k]:
			var d: float = q[0].distance_squared_to(aim)
			if d < 16000.0: near.append([d, q])
	near.sort_custom(func(a, b): return a[0] < b[0])
	# keep lights that are still wanted where they are, so shadows and highlights do not flicker
	var want := {}
	for i in mini(count, near.size()): want[near[i][1][0]] = near[i]
	var free: Array[SpotLight3D] = []
	for l in _pool:
		if l.visible and want.has(l.position): _apply(l, want[l.position], night); want.erase(l.position)
		else: free.append(l)
	for p in want:
		var l: SpotLight3D = free.pop_back(); l.position = p; l.light_color = want[p][1][1]; l.visible = true; _apply(l, want[p], night)
	for l in free: l.visible = false

func _apply(l: SpotLight3D, q: Array, night: float) -> void:
	l.light_energy = 105.0 * night * smoothstep(118.0, 85.0, sqrt(q[0]))
