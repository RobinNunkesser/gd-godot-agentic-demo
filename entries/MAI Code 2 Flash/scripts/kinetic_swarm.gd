extends MultiMeshInstance3D
class_name PhaseShiftSwarm

const COUNT := 1800
var _shader_mat: ShaderMaterial


func setup(surface_shader: Shader) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _build_mesh()
	mm.instance_count = COUNT
	multimesh = mm

	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = surface_shader
	material_override = _shader_mat


func _build_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0.0, 0.22, 0.0)
	var bottom := Vector3(0.0, -0.22, 0.0)
	var left := Vector3(-0.12, 0.0, 0.0)
	var right := Vector3(0.12, 0.0, 0.0)
	var front := Vector3(0.0, 0.0, 0.12)
	var back := Vector3(0.0, 0.0, -0.12)
	var triangles := [
		[top, right, front], [top, front, left], [top, left, back], [top, back, right],
		[bottom, front, right], [bottom, left, front], [bottom, back, left], [bottom, right, back]
	]
	for tri in triangles:
		var normal: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
		for vertex in tri:
			tool.set_normal(normal)
			tool.add_vertex(vertex)
	return tool.commit()


func update_swarm(t: float, kick: float, snare: float, rms: float, act: float) -> void:
	if multimesh == null:
		return
	_shader_mat.set_shader_parameter("u_time", t)
	_shader_mat.set_shader_parameter("u_act", act)
	_shader_mat.set_shader_parameter("u_kick", kick)
	_shader_mat.set_shader_parameter("u_rms", rms)

	for i in range(COUNT):
		var n := float(i) / float(COUNT)
		var seed := float((i * 57 % 997)) / 997.0
		var theta := n * TAU * 11.0 + t * (0.22 + seed * 0.22)
		var phi := seed * TAU + t * (0.31 + act * 0.07)

		var torus := Vector3(
			(7.5 + sin(theta * 3.0 + t) * 0.7 + kick) * cos(theta),
			2.0 + cos(phi * 2.0 - t) * 2.2,
			(7.5 + cos(phi * 2.0 - t) * 0.7) * sin(theta)
		)

		var spiral_radius := 2.5 + n * 9.0
		var spiral_angle := n * TAU * 8.0 - t * (0.8 + act * 0.15)
		var spiral := Vector3(
			cos(spiral_angle) * spiral_radius,
			-4.5 + n * 13.0 + sin(t * 2.0 + n * 20.0) * (1.0 + rms),
			sin(spiral_angle) * spiral_radius
		)

		var wave_angle := seed * TAU + t * 0.65
		var wave := Vector3(
			cos(wave_angle) * (5.0 + 5.0 * sin(n * PI)),
			sin(n * TAU * 3.0 + t * 2.0) * 5.0,
			sin(wave_angle) * (5.0 + 5.0 * cos(n * PI))
		)

		var collapse := clampf((t - 45.0) / 15.0, 0.0, 1.0)
		var shell_dir := Vector3(cos(theta) * sin(phi), cos(phi), sin(theta) * sin(phi)).normalized()
		var resolution := Vector3(0.0, 2.0, 0.0) + shell_dir * lerpf(12.0, 2.2, collapse)

		var w0 := clampf(1.0 - absf(act - 0.0), 0.0, 1.0)
		var w1 := clampf(1.0 - absf(act - 1.0), 0.0, 1.0)
		var w2 := clampf(1.0 - absf(act - 2.0), 0.0, 1.0)
		var w3 := clampf(1.0 - absf(act - 3.0), 0.0, 1.0)
		var pos := torus * w0 + spiral * w1 + wave * w2 + resolution * w3

		var scale_value := 0.45 + 0.55 * seed + kick * 0.55
		var basis := Basis.from_euler(Vector3(phi, theta + t, snare * 0.18)).scaled(Vector3.ONE * scale_value)
		multimesh.set_instance_transform(i, Transform3D(basis, pos))
		multimesh.set_instance_custom_data(i, Color(n, seed, rms, snare))
