extends MultiMeshInstance3D

## ACT I + CODA: 6000 GPU-animated photons. CPU only seeds the instances once;
## the vertex shader turns spiral galaxy -> star sphere -> burst -> collapse.

const SHADER := preload("res://entries/Claude Opus 5.5/shaders/photon_swarm.gdshader")
const COUNT := 6000

var mat: ShaderMaterial


func _ready() -> void:
	build()


func build() -> void:
	if multimesh != null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 5505
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	mat = ShaderMaterial.new()
	mat.shader = SHADER
	quad.material = mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = COUNT
	var golden := PI * (3.0 - sqrt(5.0))
	for i in range(COUNT):
		# spiral galaxy with three arms
		var arm := float(i % 3) * TAU / 3.0
		var r := 6.0 + pow(rng.randf(), 0.7) * 42.0
		var a := arm + r * 0.17 + rng.randfn(0.0, 0.28)
		var y := rng.randfn(0.0, 1.2) * (1.0 + 8.0 / r)
		var pos := Vector3(cos(a) * r, y, sin(a) * r)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos))
		# Fibonacci sphere target direction
		var fy := 1.0 - 2.0 * (float(i) + 0.5) / float(COUNT)
		var fr := sqrt(1.0 - fy * fy)
		var fa := golden * float(i)
		mm.set_instance_custom_data(i, Color(cos(fa) * fr, fy, sin(fa) * fr, rng.randf()))
	multimesh = mm
	custom_aabb = AABB(Vector3(-80, -80, -80), Vector3(160, 160, 160))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func apply(t: float, a: Dictionary, morph: float, burst: float, collapse: float, fade: float) -> void:
	visible = fade > 0.001
	if not visible or mat == null:
		return
	mat.set_shader_parameter("u_time", t)
	mat.set_shader_parameter("u_morph", morph)
	mat.set_shader_parameter("u_burst", burst)
	mat.set_shader_parameter("u_collapse", collapse)
	mat.set_shader_parameter("u_kick", float(a.get("kick", 0.0)))
	mat.set_shader_parameter("u_high", float(a.get("high", 0.0)))
	mat.set_shader_parameter("u_low", float(a.get("low", 0.0)))
	mat.set_shader_parameter("u_fade", fade)
