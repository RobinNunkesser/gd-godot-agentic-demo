extends Node
class_name ComputeField

const SHADER_PATH := "res://entries/Gemini 4 Hydrogen/shaders/plasma_field.glsl"
const TEX_SIZE := 256

var _rd: RenderingDevice = null
var _shader_rid: RID
var _pipeline_rid: RID
var _texture_rid: RID
var _uniform_set_rid: RID
var _tex_rd: Texture2DRD = null
var _initialized: bool = false


func setup() -> bool:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		# Headless mode has no RenderingDevice; gracefully skip GPU compute.
		return false

	var shader_file: RDShaderFile = load(SHADER_PATH)
	if shader_file == null:
		push_warning("ComputeField: Failed to load shader at " + SHADER_PATH)
		return false

	var spirv: RDShaderSPIRV = shader_file.get_spirv()
	if spirv == null or not spirv.compile_error_compute.is_empty():
		push_warning("ComputeField: SPIR-V compile error: " + (spirv.compile_error_compute if spirv else "null"))
		return false

	_shader_rid = _rd.shader_create_from_spirv(spirv)
	if not _shader_rid.is_valid():
		return false

	_pipeline_rid = _rd.compute_pipeline_create(_shader_rid)

	var fmt := RDTextureFormat.new()
	fmt.width = TEX_SIZE
	fmt.height = TEX_SIZE
	fmt.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	fmt.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT

	_texture_rid = _rd.texture_create(fmt, RDTextureView.new())

	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	uniform.binding = 0
	uniform.add_id(_texture_rid)
	_uniform_set_rid = _rd.uniform_set_create([uniform], _shader_rid, 0)

	_tex_rd = Texture2DRD.new()
	_tex_rd.texture_rd_rid = _texture_rid
	_initialized = true
	return true


func is_active() -> bool:
	return _initialized


func get_texture() -> Texture2DRD:
	return _tex_rd


func dispatch(t: float, kick: float, snare: float, rms: float, act_f: float) -> void:
	if not _initialized or _rd == null:
		return

	var push_bytes := PackedFloat32Array([t, kick, snare, rms, act_f, 0.0, 0.0, 0.0]).to_byte_array()
	var compute_list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(compute_list, _pipeline_rid)
	_rd.compute_list_bind_uniform_set(compute_list, _uniform_set_rid, 0)
	_rd.compute_list_set_push_constant(compute_list, push_bytes, push_bytes.size())
	_rd.compute_list_dispatch(compute_list, TEX_SIZE / 8, TEX_SIZE / 8, 1)
	_rd.compute_list_end()


func _exit_tree() -> void:
	if _rd == null:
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
	_initialized = false
