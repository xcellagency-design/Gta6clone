extends SceneTree
## Renders one effect on an empty road:  godot --path . --fixed-fps 60 -s tests/fx_shot.gd -- OUT.png [slide|sparks]
## Rendering stays off until the effect starts; this relies on --fixed-fps.
var mode := "slide"
var k := 0; var car; var fx; var c; var drawn := 0; var fx_night := 0.0
func _initialize():
	RenderingServer.render_loop_enabled = false; if OS.get_cmdline_user_args().size() > 1: mode = OS.get_cmdline_user_args()[1]
	var fl := StaticBody3D.new(); var cs := CollisionShape3D.new(); cs.shape = WorldBoundaryShape3D.new(); fl.add_child(cs); root.add_child(fl)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(800, 800); g.mesh = pm; g.material_override = load("res://game/world/materials.gd").world("g_road"); root.add_child(g)
	var at = load("res://game/world/atmosphere.gd").new(); root.add_child(at); at.apply("day" if mode == "slide" else "clear_night"); fx_night = at.night
	var SaveCls = load("res://game/save/save_store.gd"); var VS = load("res://game/vehicles/vehicle_spec.gd"); car = load("res://game/vehicles/vehicle_controller.gd").new(); car.configure(VS.load_spec("halloran_vesper"), VS.load_preset("street")); root.add_child(car)
	var look = load("res://game/vehicles/vehicle_visual.gd").new(); car.add_child(look); look.setup(car, SaveCls.fresh().look); fx = load("res://game/vehicles/vehicle_fx.gd").new(); car.add_child(fx); fx.setup(car); fx.night = fx_night; if mode == "sparks": look.set_lights(true) if look.has_method("set_lights") else null
	car.place(Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 0))); car.throttle = 1.0; c = Camera3D.new(); root.add_child(c); c.current = true; c.fov = 55
func _physics_process(_d):
	k += 1
	if k == 560 and mode == "slide": car.throttle = 0.0; car.handbrake = 1.0; car.steer = 0.8
	if drawn == 34 and mode == "sparks": car.hit_point = car.to_global(Vector3(-0.95, 0.5, -1.6)); root.get_node("/root/Events").vehicle_impact.emit(car, 8.0); drawn += 1
	if k > 580: RenderingServer.render_loop_enabled = true
	return false
func _process(_d):
	var p = car.global_position; c.global_position = p + (Vector3(5.5, 2.4, -8.5) if mode == "slide" else Vector3(-4.0, 1.5, -6.5)); c.look_at(p + Vector3(0, 0.3, 0))
	if RenderingServer.render_loop_enabled: drawn += 1
	if drawn == 46: await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0]); print("v ", car.speed, " marks ", fx._next, " smoke ", fx._smoke[0].emitting); quit()
	return false
