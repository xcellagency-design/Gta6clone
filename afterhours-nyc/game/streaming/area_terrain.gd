class_name AreaTerrain
extends Node3D
## Always-resident ground for a whole area: a 16 m height grid drawn with the 1 px/m map, and
## a matching collider just below the detailed surface.

var drop := 0.08  # how far the coarse skin sits under the detailed surface
var x0 := 0.0
var z0 := 0.0
var step := 16.0
var nx := 0
var nz := 0
var grid: PackedFloat32Array
var map: Texture2D
var map_rect := Rect2()

func build(dir: String, manifest: Dictionary, visuals: bool) -> void:
	var t: Dictionary = manifest.terrain
	x0 = t.x0; z0 = t.z0; step = t.step; nx = int(t.nx); nz = int(t.nz)
	grid = FileAccess.get_file_as_bytes(dir.path_join("terrain.bin")).to_float32_array()
	map_rect = Rect2(x0, z0, (nx - 1) * step, (nz - 1) * step)
	assert(grid.size() == nx * nz)
	# the detailed surface is bilinear inside a tile, this one is two triangles: allow for the twist
	var twist := 0.0
	for j in nz - 1:
		for i in nx - 1: twist = maxf(twist, absf(grid[j * nx + i] + grid[(j + 1) * nx + i + 1] - grid[j * nx + i + 1] - grid[(j + 1) * nx + i]))
	drop = 0.06 + twist * 0.25
	var v := PackedVector3Array(); v.resize(nx * nz); var idx := PackedInt32Array(); idx.resize((nx - 1) * (nz - 1) * 6)
	for j in nz:
		for i in nx: v[j * nx + i] = Vector3(x0 + i * step, grid[j * nx + i], z0 + j * step)
	var k := 0
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i; var b := a + 1; var c := a + nx; var d := c + 1
			for q in [a, b, d, a, d, c]: idx[k] = q; k += 1
	var faces := PackedVector3Array(); faces.resize(idx.size())
	for i in idx.size(): faces[i] = v[idx[i]]
	var body := StaticBody3D.new(); body.collision_layer = 1; body.collision_mask = 0; body.position.y = -drop - 0.02; body.set_meta(&"surface", &"asphalt")
	var s := ConcavePolygonShape3D.new(); s.set_faces(faces); var cs := CollisionShape3D.new(); cs.shape = s; body.add_child(cs); add_child(body)
	map = load(dir.path_join("ground.png")) if dir.begins_with("res://") else null
	if not visuals: return
	var nrm := PackedVector3Array(); nrm.resize(v.size())
	for j in nz:
		for i in nx:
			var hx := grid[j * nx + mini(i + 1, nx - 1)] - grid[j * nx + maxi(i - 1, 0)]; var hz := grid[mini(j + 1, nz - 1) * nx + i] - grid[maxi(j - 1, 0) * nx + i]
			nrm[j * nx + i] = Vector3(-hx, 2.0 * step, -hz).normalized()
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = nrm; a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mat := ShaderMaterial.new(); mat.shader = preload("res://game/shaders/far_ground.gdshader"); mat.set_shader_parameter("map", map); mat.set_shader_parameter("noise_tex", Materials.tex("noise")); mat.set_shader_parameter("rect", Vector4(map_rect.position.x, map_rect.position.y, map_rect.size.x, map_rect.size.y))
	m.surface_set_material(0, mat)
	var mi := MeshInstance3D.new(); mi.mesh = m; mi.position.y = -drop; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(mi)

## Bilinear, exactly as tools/world_builder/geom.py samples it.
func height(x: float, z: float) -> float:
	var u := clampf((x - x0) / step, 0.0, nx - 1.001); var w := clampf((z - z0) / step, 0.0, nz - 1.001)
	var i := int(u); var j := int(w); var fx := u - i; var fz := w - j
	return lerpf(lerpf(grid[j * nx + i], grid[j * nx + i + 1], fx), lerpf(grid[(j + 1) * nx + i], grid[(j + 1) * nx + i + 1], fx), fz)
