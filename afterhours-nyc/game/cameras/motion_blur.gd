class_name MotionBlur
extends CompositorEffect
## Per-pixel motion blur on the velocity buffer, run on the GPU after transparent objects and
## before glow and tone mapping. Exposure is a fixed time, so the look does not depend on frame rate.

const LEVELS := ["Off", "Subtle", "Strong"]
const SHUTTER := [0.0, 1.0 / 180.0, 1.0 / 75.0]  # seconds of exposure
const TAPS := [6.0, 10.0, 16.0]                  # by graphics quality

var shutter_s := 0.0
var taps := 10.0
var near := 0.08
var dt_override := 0.0  # for offline captures, where the wall clock says nothing about game time
var frames := 0  # passes actually dispatched, read by tests
var _rd: RenderingDevice
var _shader: RID
var _pipe: RID
var _linear: RID
var _nearest: RID
var _prev := Projection.IDENTITY
var _have_prev := false
var _last_us := 0
var _dt := 1.0 / 60.0

func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color = true; access_resolved_depth = true; needs_motion_vectors = true
	RenderingServer.call_on_render_thread(_setup)

func configure(level: int, quality: int) -> void:
	shutter_s = SHUTTER[clampi(level, 0, 2)]; taps = TAPS[clampi(quality, 0, 2)]; enabled = shutter_s > 0.0

## Share of one frame's movement that is exposed, for a frame that took `dt` seconds.
static func exposure(shutter: float, dt: float) -> float: return clampf(shutter / maxf(dt, 0.001), 0.0, 1.0)

func _setup() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null: return
	var f: RDShaderFile = load("res://game/shaders/motion_blur.glsl"); var sp := f.get_spirv()
	if sp.compile_error_compute: push_error("motion blur: " + sp.compile_error_compute); return
	_shader = _rd.shader_create_from_spirv(sp); _pipe = _rd.compute_pipeline_create(_shader)
	var s := RDSamplerState.new(); s.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR; s.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR; _linear = _rd.sampler_create(s)
	_nearest = _rd.sampler_create(RDSamplerState.new())

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd:
		for r in [_shader, _linear, _nearest]: if r.is_valid(): _rd.free_rid(r)

func _tex(binding: int, sampler: RID, t: RID) -> RDUniform:
	var u := RDUniform.new(); u.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE; u.binding = binding; u.add_id(sampler); u.add_id(t); return u

func _render_callback(_type: int, data: RenderData) -> void:
	if _rd == null or not _pipe.is_valid(): return
	var b: RenderSceneBuffersRD = data.get_render_scene_buffers(); var sd := data.get_render_scene_data()
	if b == null or sd == null: return
	var size := b.get_internal_size()
	if size.x == 0 or size.y == 0: return
	# camera movement since the last frame, for pixels that carry no velocity of their own
	var fix := Projection(Vector4(1, 0, 0, 0), Vector4(0, -1, 0, 0), Vector4(0, 0, -0.5, 0), Vector4(0, 0, 0.5, 1))
	var vp := fix * sd.get_cam_projection() * Projection(sd.get_cam_transform().affine_inverse())
	var now := Time.get_ticks_usec(); var dt := (now - _last_us) / 1e6; _last_us = now
	if dt_override > 0.0: _dt = dt_override
	elif dt < 0.25: _dt = lerpf(_dt, dt, 0.25)
	var re := (_prev if _have_prev else vp) * vp.inverse(); _prev = vp; _have_prev = true
	var vel := b.get_velocity_texture()
	if not vel.is_valid(): return
	if not b.has_texture(&"motion_blur", &"scratch"):
		b.create_texture(&"motion_blur", &"scratch", RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT, RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT, RenderingDevice.TEXTURE_SAMPLES_1, size, 1, 1, true, false)
	var color := b.get_color_layer(0, false); var scratch := b.get_texture_slice(&"motion_blur", &"scratch", 0, 0, 1, 1); var depth := b.get_depth_layer(0, false); vel = b.get_velocity_layer(0, false)
	var groups := Vector2i(ceili(size.x / 8.0), ceili(size.y / 8.0))
	for copy in 2:
		var pc := PackedFloat32Array()
		for c in 4: var v: Vector4 = re[c]; pc.append_array([v.x, v.y, v.z, v.w])
		pc.append_array([size.x, size.y, exposure(shutter_s, _dt), 0.06, taps, copy, near, frames % 64])
		var im := RDUniform.new(); im.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE; im.binding = 0; im.add_id(color if copy else scratch)
		var set0 := UniformSetCacheRD.get_cache(_shader, 0, [im, _tex(1, _linear, scratch if copy else color), _tex(2, _nearest, depth), _tex(3, _nearest, vel)])
		var l := _rd.compute_list_begin(); _rd.compute_list_bind_compute_pipeline(l, _pipe); _rd.compute_list_bind_uniform_set(l, set0, 0)
		var bytes := pc.to_byte_array(); _rd.compute_list_set_push_constant(l, bytes, bytes.size()); _rd.compute_list_dispatch(l, groups.x, groups.y, 1); _rd.compute_list_end()
	frames += 1
