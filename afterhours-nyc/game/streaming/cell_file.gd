class_name CellFile
extends RefCounted
## Reader for AHC1 world cells (see tools/world_builder/cellfile.py). Safe to run on a worker
## thread: it only touches files and packed arrays, never the scene tree or the servers.

const ZSTD := FileAccess.COMPRESSION_ZSTD

static func parse(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return {"error": "cannot open %s" % path}
	if f.get_buffer(4).get_string_from_ascii() != "AHC1": return {"error": "bad magic in %s" % path}
	var n := f.get_32()
	if n <= 0 or n > f.get_length() - 8: return {"error": "bad header length in %s" % path}
	var h: Variant = JSON.parse_string(f.get_buffer(n).get_string_from_utf8())
	if not h is Dictionary or int(h.get("v", 0)) != 1: return {"error": "bad header in %s" % path}
	var raw := f.get_buffer(f.get_length() - f.get_position()).decompress(int(h.raw_size), ZSTD)
	if raw.size() != int(h.raw_size): return {"error": "payload of %s is damaged" % path}
	var out := {"cx": int(h.cx), "cz": int(h.cz), "size": int(h.size), "tris": int(h.tris), "raw_size": raw.size(), "meshes": [], "collision": {}, "props": {}}
	for m in h.meshes:
		var vc := int(m.vc); var a := []; a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = _bytes(raw, m.p, vc * 12).to_vector3_array()
		a[Mesh.ARRAY_INDEX] = _bytes(raw, m.i, int(m.ic) * 4).to_int32_array()
		if m.has("nr"): a[Mesh.ARRAY_NORMAL] = _bytes(raw, m.nr, vc * 12).to_vector3_array()
		if m.has("uv"): a[Mesh.ARRAY_TEX_UV] = _bytes(raw, m.uv, vc * 8).to_vector2_array()
		if m.has("u2"): a[Mesh.ARRAY_TEX_UV2] = _bytes(raw, m.u2, vc * 8).to_vector2_array()
		if m.has("c"): a[Mesh.ARRAY_COLOR] = _bytes(raw, m.c, vc * 16).to_color_array()
		out.meshes.append({"name": m.n, "arrays": a, "lines": m.has("lines")})
	for s in h.collision:
		out.collision[s] = _bytes(raw, h.collision[s].o, int(h.collision[s].vc) * 12).to_vector3_array()
	for k in h.props:
		out.props[k] = _bytes(raw, h.props[k].o, int(h.props[k].c) * 24).to_float32_array()
	return out

static func _bytes(raw: PackedByteArray, at: Variant, size: int) -> PackedByteArray:
	return raw.slice(int(at), int(at) + size)
