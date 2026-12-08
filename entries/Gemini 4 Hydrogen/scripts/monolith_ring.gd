extends Node3D
class_name MonolithRing

const MONOLITH_COUNT := 16
const RING_RADIUS := 13.5

var _monoliths: Array[MeshInstance3D] = []
var _mat: StandardMaterial3D = null


func setup() -> void:
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.05, 0.07, 0.11)
	_mat.metallic = 0.92
	_mat.roughness = 0.14
	_mat.emission_enabled = true
	_mat.emission = Color(0.05, 0.45, 0.85)
	_mat.emission_energy_multiplier = 0.35

	var mesh := _build_obelisk_mesh()
	for i in range(MONOLITH_COUNT):
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

		var angle := (float(i) / float(MONOLITH_COUNT)) * TAU
		mi.position = Vector3(cos(angle) * RING_RADIUS, 0.0, sin(angle) * RING_RADIUS)
		mi.look_at_from_position(mi.position, Vector3(0.0, 2.5, 0.0), Vector3.UP)
		add_child(mi)
		_monoliths.append(mi)


func _build_obelisk_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Tapered hexagonal/quad obelisk
	var bw := 0.55
	var tw := 0.22
	var h := 6.5
	var b := [
		Vector3(-bw, 0.0, -bw), Vector3(bw, 0.0, -bw),
		Vector3(bw, 0.0, bw), Vector3(-bw, 0.0, bw)
	]
	var top := [
		Vector3(-tw, h, -tw), Vector3(tw, h, -tw),
		Vector3(tw, h, tw), Vector3(-tw, h, tw)
	]
	var apex := Vector3(0.0, h + 1.1, 0.0)

	for i in range(4):
		var n_i := (i + 1) % 4
		_add_tri(st, b[i], top[i], top[n_i])
		_add_tri(st, b[i], top[n_i], b[n_i])
		_add_tri(st, top[i], apex, top[n_i])

	return st.commit()


func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (c - a).cross(b - a).normalized()
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_normal(n)
	st.add_vertex(c)


func update_ring(t: float, kick: float, snare: float, rms: float, act_f: float) -> void:
	if _mat != null:
		var c0 := Color(0.05, 0.55, 1.0)
		var c1 := Color(1.0, 0.2, 0.6)
		var c2 := Color(0.2, 1.0, 0.75)
		var c3 := Color(1.0, 0.75, 0.2)
		var col := c0.lerp(c1, clampf(act_f, 0.0, 1.0))
		col = col.lerp(c2, clampf(act_f - 1.0, 0.0, 1.0))
		col = col.lerp(c3, clampf(act_f - 2.0, 0.0, 1.0))
		_mat.emission = col
		_mat.emission_energy_multiplier = 0.25 + kick * 1.1 + snare * 0.6

	for i in range(_monoliths.size()):
		var mi := _monoliths[i]
		var angle := (float(i) / float(MONOLITH_COUNT)) * TAU + t * 0.08
		var wave := sin(float(i) * 0.75 + t * 2.2)
		var r := RING_RADIUS + wave * (0.6 + kick * 1.4)
		var y_off := -1.8 + wave * (0.8 + rms * 1.8)
		mi.position = Vector3(cos(angle) * r, y_off, sin(angle) * r)
		mi.look_at_from_position(mi.position, Vector3(0.0, 2.5 + kick * 1.2, 0.0), Vector3.UP)
		mi.scale = Vector3(1.0, 0.85 + rms * 0.55 + kick * 0.25, 1.0)
