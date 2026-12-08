extends Node3D

## ACT III: procedural (3,5) torus-knot tube (parallel-transport frames, ArrayMesh)
## + 1800 crystal shards that orbit the same curve, evaluated on the GPU.

const KNOT_SHADER := preload("res://entries/Claude Opus 5.5/shaders/canticle_knot.gdshader")
const SHARD_SHADER := preload("res://entries/Claude Opus 5.5/shaders/knot_shards.gdshader")
const P := 3
const Q := 5
const SCALE := 2.2
const SEGMENTS := 900
const RADIAL := 20
const TUBE_RADIUS := 0.42
const SHARDS := 1800

var tube: MeshInstance3D
var shards: MultiMeshInstance3D
var tube_mat: ShaderMaterial
var shard_mat: ShaderMaterial


static func knot_point(s: float) -> Vector3:
	var ph := s * TAU
	var r := cos(Q * ph) + 2.0
	return Vector3(r * cos(P * ph), -sin(Q * ph), r * sin(P * ph)) * SCALE


func _ready() -> void:
	build()


func build() -> void:
	if tube != null:
		return
	tube_mat = ShaderMaterial.new()
	tube_mat.shader = KNOT_SHADER
	tube = MeshInstance3D.new()
	tube.name = "KnotTube"
	tube.mesh = _build_tube()
	tube.material_override = tube_mat
	add_child(tube)

	shard_mat = ShaderMaterial.new()
	shard_mat.shader = SHARD_SHADER
	var gem := SphereMesh.new()  # low-poly sphere == faceted octahedral crystal
	gem.radius = 1.0
	gem.height = 2.6
	gem.radial_segments = 4
	gem.rings = 2
	gem.material = shard_mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = gem
	mm.instance_count = SHARDS
	var rng := RandomNumberGenerator.new()
	rng.seed = 3535
	for i in range(SHARDS):
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf() * TAU, 0.55 + rng.randf() * 1.1, 0.3 + rng.randf()))
	shards = MultiMeshInstance3D.new()
	shards.name = "KnotShards"
	shards.multimesh = mm
	shards.custom_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
	add_child(shards)


func _build_tube() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	# parallel transport frame
	var t0 := (knot_point(0.0005) - knot_point(0.0)).normalized()
	var n := t0.cross(Vector3.UP).normalized()
	for i in range(SEGMENTS + 1):
		var s := float(i) / float(SEGMENTS)
		var c := knot_point(s)
		var tg := (knot_point(s + 0.0005) - c).normalized()
		n = (n - tg * n.dot(tg)).normalized()
		var b := tg.cross(n)
		for j in range(RADIAL + 1):
			var a := float(j) / float(RADIAL) * TAU
			var dir := n * cos(a) + b * sin(a)
			verts.append(c + dir * TUBE_RADIUS)
			norms.append(dir)
			uvs.append(Vector2(s, float(j) / float(RADIAL)))
	var row := RADIAL + 1
	for i in range(SEGMENTS):
		for j in range(RADIAL):
			var v0 := i * row + j
			var v1 := v0 + 1
			var v2 := v0 + row
			var v3 := v2 + 1
			idx.append_array(PackedInt32Array([v0, v2, v1, v1, v2, v3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func apply(t: float, a: Dictionary, reveal: float, burst: float, note_ages: PackedFloat32Array, note_pos: PackedFloat32Array, glow: float) -> void:
	visible = reveal > 0.0
	if not visible or tube_mat == null:
		return
	var na := Vector4(-1, -1, -1, -1)
	var np := Vector4.ZERO
	for i in range(mini(4, note_ages.size())):
		na[i] = note_ages[i]
		np[i] = note_pos[i]
	for m: ShaderMaterial in [tube_mat, shard_mat]:
		m.set_shader_parameter("u_time", t)
		m.set_shader_parameter("u_reveal", reveal)
		m.set_shader_parameter("u_kick", float(a.get("kick", 0.0)))
		m.set_shader_parameter("u_glow", glow)
	tube_mat.set_shader_parameter("u_snare", float(a.get("snare", 0.0)))
	tube_mat.set_shader_parameter("u_mid", float(a.get("mid", 0.0)))
	tube_mat.set_shader_parameter("u_high", float(a.get("high", 0.0)))
	tube_mat.set_shader_parameter("u_note_ages", na)
	tube_mat.set_shader_parameter("u_note_pos", np)
	shard_mat.set_shader_parameter("u_burst", burst)
	tube.visible = burst < 0.98
