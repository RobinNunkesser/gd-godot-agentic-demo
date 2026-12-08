extends MultiMeshInstance3D
class_name KineticSwarm

const INSTANCE_COUNT := 2400

var _shader_mat: ShaderMaterial = null
var _seeds: PackedFloat32Array = PackedFloat32Array()


func setup(shard_shader: Shader) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _build_octahedron_mesh()
	mm.instance_count = INSTANCE_COUNT
	multimesh = mm

	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = shard_shader
	material_override = _shader_mat

	_seeds.resize(INSTANCE_COUNT)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260407
	for i in range(INSTANCE_COUNT):
		_seeds[i] = rng.randf()


func _build_octahedron_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var top := Vector3(0.0, 0.22, 0.0)
	var bot := Vector3(0.0, -0.22, 0.0)
	var p0 := Vector3(0.11, 0.0, 0.0)
	var p1 := Vector3(0.0, 0.0, 0.11)
	var p2 := Vector3(-0.11, 0.0, 0.0)
	var p3 := Vector3(0.0, 0.0, -0.11)

	var tris := [
		[top, p0, p1], [top, p1, p2], [top, p2, p3], [top, p3, p0],
		[bot, p1, p0], [bot, p2, p1], [bot, p3, p2], [bot, p0, p3],
	]
	for tri in tris:
		var a: Vector3 = tri[0]
		var b: Vector3 = tri[1]
		var c: Vector3 = tri[2]
		var n := (c - a).cross(b - a).normalized()
		st.set_normal(n)
		st.add_vertex(a)
		st.set_normal(n)
		st.add_vertex(b)
		st.set_normal(n)
		st.add_vertex(c)

	return st.commit()


func update_swarm(t: float, kick: float, snare: float, rms: float, act_f: float) -> void:
	if multimesh == null:
		return

	if _shader_mat != null:
		_shader_mat.set_shader_parameter("u_time", t)
		_shader_mat.set_shader_parameter("u_kick", kick)
		_shader_mat.set_shader_parameter("u_snare", snare)
		_shader_mat.set_shader_parameter("u_act", act_f)

	var w0 := clampf(1.0 - absf(act_f - 0.0), 0.0, 1.0)
	var w1 := clampf(1.0 - absf(act_f - 1.0), 0.0, 1.0)
	var w2 := clampf(1.0 - absf(act_f - 2.0), 0.0, 1.0)
	var w3 := clampf(1.0 - absf(act_f - 3.0), 0.0, 1.0)

	# Supernova shockwave in Act IV (t >= 52.5s)
	var nova := clampf((t - 52.5) / 4.0, 0.0, 1.0)
	var collapse := clampf((t - 45.0) / 7.5, 0.0, 1.0) * (1.0 - nova)

	for i in range(INSTANCE_COUNT):
		var id_norm := float(i) / float(INSTANCE_COUNT)
		var seed_v := _seeds[i]
		var theta := id_norm * TAU * 18.0 + t * (0.45 + seed_v * 0.35)
		var phi := seed_v * TAU + t * 0.7

		# Act 0: Toroidal Quantum Lattice
		var maj_r := 8.5 + sin(theta * 3.0 + t) * (0.6 + kick * 1.1)
		var min_r := 2.4 + cos(phi * 2.0 - t * 1.5) * 0.5
		var p_torus := Vector3(
			(maj_r + min_r * cos(phi)) * cos(theta),
			2.5 + min_r * sin(phi) + sin(id_norm * 20.0 + t) * 0.4,
			(maj_r + min_r * cos(phi)) * sin(theta)
		)

		# Act 1: Chaotic Kinetic Ribbon Swarm
		var ribbon_r := 5.0 + 7.5 * seed_v + snare * 1.8
		var ribbon_a := id_norm * TAU * 8.0 - t * (1.4 + seed_v)
		var p_ribbon := Vector3(
			cos(ribbon_a) * ribbon_r,
			2.5 + sin(ribbon_a * 2.5 + t * 2.2) * (3.2 + rms * 2.5),
			sin(ribbon_a) * ribbon_r
		)

		# Act 2: Cathedral Double-Helix Vortex
		var helix_strand := 1.0 if (i % 2 == 0) else -1.0
		var helix_y := -4.0 + fmod(id_norm * 16.0 + t * 1.8, 16.0)
		var helix_r := 4.2 + sin(helix_y * 0.45 + t) * 1.6 + kick * 0.9
		var helix_a := helix_y * 0.85 + t * 1.6 + (PI if helix_strand < 0.0 else 0.0)
		var p_helix := Vector3(
			cos(helix_a) * helix_r,
			2.5 + helix_y,
			sin(helix_a) * helix_r
		)

		# Act 3: Singularity Collapse -> Supernova Expansion
		var dir_sphere := Vector3(
			cos(theta) * sin(phi),
			cos(phi),
			sin(theta) * sin(phi)
		).normalized()
		var p_singularity := Vector3(0.0, 2.5, 0.0) + dir_sphere * (
			lerpf(11.0, 1.8, collapse) + nova * (18.0 + seed_v * 14.0)
		)

		var pos := p_torus * w0 + p_ribbon * w1 + p_helix * w2 + p_singularity * w3
		var scale_val := (0.65 + 0.75 * seed_v) * (1.0 + kick * 0.45)

		var rot_y := theta + t * (1.5 + seed_v)
		var rot_x := phi * 0.5 + t
		var basis := Basis.from_euler(Vector3(rot_x, rot_y, 0.0)).scaled(Vector3.ONE * scale_val)
		multimesh.set_instance_transform(i, Transform3D(basis, pos))

		var local_e := 0.5 + 0.5 * sin(id_norm * 30.0 - t * 6.0)
		var flash := snare * (1.0 if (i % 5 == 0) else 0.25)
		multimesh.set_instance_custom_data(i, Color(id_norm, local_e, rms, flash))
