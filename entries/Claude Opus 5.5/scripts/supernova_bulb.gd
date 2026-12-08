extends MeshInstance3D

## ACT IV: raymarched Mandelbulb. A unit proxy cube (scaled by this node) hosts
## the sphere-tracing shader; the fractal power breathes with the bass.

const SHADER := preload("res://entries/Claude Opus 5.5/shaders/supernova_bulb.gdshader")
const BASE_SCALE := 3.6

var mat: ShaderMaterial


func _ready() -> void:
	build()


func build() -> void:
	if mesh != null:
		return
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 2.6  # matches HALF = 1.3 in the shader
	mesh = box
	mat = ShaderMaterial.new()
	mat.shader = SHADER
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 2.0


func apply(t: float, a: Dictionary, size: float, power: float, hue: float, dissolve: float, glow: float) -> void:
	visible = size > 0.001
	if not visible or mat == null:
		return
	scale = Vector3.ONE * BASE_SCALE * size
	rotation = Vector3(0.25 * sin(t * 0.13), t * 0.12, 0.0)
	mat.set_shader_parameter("u_time", t)
	mat.set_shader_parameter("u_power", power)
	mat.set_shader_parameter("u_kick", float(a.get("kick", 0.0)))
	mat.set_shader_parameter("u_low", float(a.get("low", 0.0)))
	mat.set_shader_parameter("u_high", float(a.get("high", 0.0)))
	mat.set_shader_parameter("u_hue", hue)
	mat.set_shader_parameter("u_dissolve", dissolve)
	mat.set_shader_parameter("u_glow", glow)
