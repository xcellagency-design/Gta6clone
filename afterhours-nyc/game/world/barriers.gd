class_name Barriers
extends Node3D
## Edge of the playable area: visible concrete barriers where a road leaves it, and an unseen
## wall all the way round.

const MARGIN := 45.0  # streets stay open a little past the nominal bounds

static func playable(manifest: Dictionary) -> Rect2:
	var b: Array = manifest.bounds; return Rect2(b[0], b[1], b[2] - b[0], b[3] - b[1]).grow(MARGIN)

func setup(streamer: WorldStreamer, visuals := true) -> void:
	var r := playable(streamer.manifest); var c := r.get_center(); var body := StaticBody3D.new(); body.collision_layer = 1; body.collision_mask = 0; body.set_meta(&"surface", &"solid"); add_child(body)
	for q in [[Vector3(c.x, 0, r.position.y - 1), Vector3(r.size.x + 4, 400, 2)], [Vector3(c.x, 0, r.end.y + 1), Vector3(r.size.x + 4, 400, 2)], [Vector3(r.position.x - 1, 0, c.y), Vector3(2, 400, r.size.y + 4)], [Vector3(r.end.x + 1, 0, c.y), Vector3(2, 400, r.size.y + 4)]]:
		var s := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = q[1]; s.shape = b; s.position = q[0]; body.add_child(s)
	if not visuals: return
	var xf: Array[Transform3D] = []
	for e in streamer.graph.edges:
		for i in e.pts.size() - 1:
			var a := e.pts[i]; var b := e.pts[i + 1]
			if r.has_point(a) == r.has_point(b): continue
			var lo := 0.0; var hi := 1.0; var inside_a := r.has_point(a)
			for k in 20:
				var m := (lo + hi) * 0.5
				if r.has_point(a.lerp(b, m)) == inside_a: lo = m
				else: hi = m
			var p := a.lerp(b, lo); var d := (b - a).normalized(); var n := Vector2(-d.y, d.x); var count := ceili((e.width + 1.0) / 2.05)
			p -= d * (2.0 if inside_a else -2.0)
			for k in count:
				var at := p + n * (k - (count - 1) * 0.5) * 2.05; xf.append(Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)), Vector3(at.x, streamer.ground_height(at.x, at.y), at.y)))
	var mesh := ArrayMesh.new(); var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prof := [Vector2(-0.30, 0), Vector2(-0.30, 0.08), Vector2(-0.13, 0.33), Vector2(-0.09, 0.82), Vector2(0.09, 0.82), Vector2(0.13, 0.33), Vector2(0.30, 0.08), Vector2(0.30, 0)]
	for i in prof.size() - 1:
		var a := Vector3(-1, prof[i].y, prof[i].x); var b := Vector3(-1, prof[i + 1].y, prof[i + 1].x); var c2 := b + Vector3(2, 0, 0); var d2 := a + Vector3(2, 0, 0)
		for v in [a, b, c2, a, c2, d2]: st.add_vertex(v)
	for s in [-1.0, 1.0]:
		for i in range(1, prof.size() - 1):
			var t := [Vector3(s, prof[0].y, prof[0].x), Vector3(s, prof[i].y, prof[i].x), Vector3(s, prof[i + 1].y, prof[i + 1].x)]
			if s < 0.0: t.reverse()
			for v in t: st.add_vertex(v)
	st.generate_normals(); st.commit(mesh)
	var mat := Materials._std(Color(0.36, 0.355, 0.34), 0.9); mat.cull_mode = BaseMaterial3D.CULL_DISABLED; mesh.surface_set_material(0, mat)
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = mesh; mm.instance_count = xf.size()
	for i in xf.size(): mm.set_instance_transform(i, xf[i])
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; add_child(mi)
	var beacon := MultiMesh.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.16, 0.16, 0.08); var em := Materials._std(Color(0.4, 0.2, 0.02), 0.4); em.emission_enabled = true; em.emission = Color(1.0, 0.5, 0.08); em.emission_energy_multiplier = 2.5; bm.material = em
	beacon.transform_format = MultiMesh.TRANSFORM_3D; beacon.mesh = bm; beacon.instance_count = xf.size() / 2
	for i in beacon.instance_count: beacon.set_instance_transform(i, xf[i * 2].translated(Vector3(0, 0.90, 0)))
	var bi := MultiMeshInstance3D.new(); bi.multimesh = beacon; bi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(bi)
