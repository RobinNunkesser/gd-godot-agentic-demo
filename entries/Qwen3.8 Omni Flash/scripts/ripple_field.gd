extends Node
class_name RippleField

## GPU compute ripple field. Wraps a RenderingDevice compute pipeline that writes a
## 256x256 RGBA16F texture: R = ground height, GB = act-tinted emission, A = wetness.
##
## In headless mode there is no RenderingDevice, so setup() returns false and every
## caller falls back to the analytic displacement inside wet_tarmac.gdshader.

const SHADER_PATH := "res://entries/Qwen3.8 Omni Flash/shaders/ripple_field.glsl"
const TEX_SIZE := 256

var _rd: RenderingDevice = null
var _shader_rid: RID = RID()
var _pipeline_rid: RID = RID()
var _texture_rid: RID = RID()
var _uniform_set_rid: RID = RID()
var _tex_rd: Texture2DRD = null
var _active := false


func setup() -> bool:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		return false

	var shader_file: RDShaderFile = load(SHADER_PATH)
	if shader_file == null:
		push_warning("RippleField: cannot load " + SHADER_PATH)
		return false

	var spirv: RDShaderSPIRV = shader_file.get_spirv()
	if spirv == null:
		push_warning("RippleField: no SPIR-V for " + SHADER_PATH)
		return false
	if not spirv.compile_error_compute.is_empty():
		push_warning("RippleField: compute compile error: " + spirv.compile_error_compute)
		return false

	_shader_rid = _rd.shader_create_from_spirv(spirv)
	if not _shader_rid.is_valid():
		push_warning("RippleField: shader_create_from_spirv failed")
		return false

	_pipeline_rid = _rd.compute_pipeline_create(_shader_rid)
	if not _pipeline_rid.is_valid():
		push_warning("RippleField: compute_pipeline_create failed")
		return false

	var fmt := RDTextureFormat.new()
	fmt.width = TEX_SIZE
	fmt.height = TEX_SIZE
	fmt.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	fmt.usage_bits = (RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
		| RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT)
	fmt.mipmaps = 1

	_texture_rid = _rd.texture_create(fmt, RDTextureView.new())
	if not _texture_rid.is_valid():
		push_warning("RippleField: texture_create failed")
		return false

	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	uniform.binding = 0
	uniform.add_id(_texture_rid)
	_uniform_set_rid = _rd.uniform_set_create([uniform], _shader_rid, 0)
	if not _uniform_set_rid.is_valid():
		push_warning("RippleField: uniform_set_create failed")
		return false

	_tex_rd = Texture2DRD.new()
	_tex_rd.texture_rd_rid = _texture_rid
	_active = true
	return true


func is_active() -> bool:
	return _active


func get_texture() -> Texture2DRD:
	return _tex_rd


func dispatch(t: float, kick: float, snare: float, rms: float,
		onset: float, act: float, glitch: float) -> void:
	if not _active or _rd == null:
		return
	var params := PackedFloat32Array([t, kick, snare, rms, onset, act, glitch, 0.0])
	var bytes := params.to_byte_array()
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline_rid)
	_rd.compute_list_bind_uniform_set(list, _uniform_set_rid, 0)
	_rd.compute_list_set_push_constant(list, bytes, bytes.size())
	_rd.compute_list_dispatch(list, TEX_SIZE / 8, TEX_SIZE / 8, 1)
	_rd.compute_list_end()


func release() -> void:
	if _rd == null:
		_active = false
		return
	if _tex_rd != null:
		_tex_rd.texture_rd_rid = RID()
		_tex_rd = null
	if _uniform_set_rid.is_valid():
		_rd.free_rid(_uniform_set_rid)
	if _pipeline_rid.is_valid():
		_rd.free_rid(_pipeline_rid)
	if _texture_rid.is_valid():
		_rd.free_rid(_texture_rid)
	if _shader_rid.is_valid():
		_rd.free_rid(_shader_rid)
	_uniform_set_rid = RID()
	_pipeline_rid = RID()
	_texture_rid = RID()
	_shader_rid = RID()
	_rd = null
	_active = false
