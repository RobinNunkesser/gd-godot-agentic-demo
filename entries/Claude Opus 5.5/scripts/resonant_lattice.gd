extends MultiMeshInstance3D

## ACT II: 48 x 48 = 2304 metal columns. Heights live entirely in the vertex
## shader (band envelopes + four expanding kick shock rings).

const SHADER := preload("res://entries/Claude Opus 5.5/shaders/resonant_lattice.gdshader")
const GRID := 48
const SPACING := 1.0

var mat: ShaderMaterial


func _ready() -> void:
	build()


func build() -> void:
	if multimesh != null:
		return
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	mat = ShaderMaterial.new()
	mat.shader = SHADER
	box.material = mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = GRID * GRID
	var half := (GRID - 1) * SPACING * 0.5
	var col_basis := Basis.from_scale(Vector3(0.82, 1.0, 0.82))
	for z in range(GRID):
		for x in range(GRID):
			var pos := Vector3(x * SPACING - half, 0.0, z * SPACING - half)
			mm.set_instance_transform(z * GRID + x, Transform3D(col_basis, pos))
	multimesh = mm
	custom_aabb = AABB(Vector3(-30, -1, -30), Vector3(60, 16, 60))


func apply(t: float, a: Dictionary, kick_ages: PackedFloat32Array, rise: float, glow: float) -> void:
	visible = rise > 0.0
	if not visible or mat == null:
		return
	mat.set_shader_parameter("u_time", t)
	mat.set_shader_parameter("u_rise", rise)
	mat.set_shader_parameter("u_low", float(a.get("low", 0.0)))
	mat.set_shader_parameter("u_mid", float(a.get("mid", 0.0)))
	mat.set_shader_parameter("u_high", float(a.get("high", 0.0)))
	mat.set_shader_parameter("u_kick", float(a.get("kick", 0.0)))
	mat.set_shader_parameter("u_snare", float(a.get("snare", 0.0)))
	mat.set_shader_parameter("u_glow", glow)
	var ages := Vector4(-1, -1, -1, -1)
	for i in range(mini(4, kick_ages.size())):
		ages[i] = kick_ages[i]
	mat.set_shader_parameter("u_kick_ages", ages)
