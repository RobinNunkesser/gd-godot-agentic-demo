extends MultiMeshInstance3D

## Controls a 3,000-instance kinetic MultiMesh crystal swarm that morphs seamlessly
## across 4 mathematical 3D formations synchronized to the audio timeline.

const INSTANCE_COUNT := 3000

var _seeds: PackedFloat32Array = PackedFloat32Array()
var _angles: PackedFloat32Array = PackedFloat32Array()
var _radii: PackedFloat32Array = PackedFloat32Array()
var _grid_coords: PackedVector3Array = PackedVector3Array()
var _initialized: bool = false


func setup() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = INSTANCE_COUNT

	# Faceted elongated diamond/crystal prism mesh
	var prism := BoxMesh.new()
	prism.size = Vector3(0.14, 0.42, 0.14)
	mm.mesh = prism

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	material_override = mat

	multimesh = mm

	_seeds.resize(INSTANCE_COUNT)
	_angles.resize(INSTANCE_COUNT)
	_radii.resize(INSTANCE_COUNT)
	_grid_coords.resize(INSTANCE_COUNT)

	var rng := RandomNumberGenerator.new()
	rng.seed = 4096

	# Precompute lattice coordinates (15 x 10 x 20 = 3000)
	var idx := 0
	for gx in range(15):
		for gy in range(10):
			for gz in range(20):
				_grid_coords[idx] = Vector3(
					(float(gx) - 7.0) * 2.1,
					(float(gy) + 0.5) * 1.35 + 1.2,
					(float(gz) - 9.5) * 2.1
				)
				_seeds[idx] = rng.randf()
				_angles[idx] = (float(idx) / float(INSTANCE_COUNT)) * TAU * 18.0 + rng.randf() * 0.4
				_radii[idx] = 3.5 + pow(rng.randf(), 0.7) * 22.0
				idx += 1

	_initialized = true


func update_swarm(t: float, audio: Dictionary, col_a: Color, col_b: Color, col_c: Color) -> void:
	if not _initialized or multimesh == null:
		return

	var kick := float(audio.get("kick", 0.0))
	var bass := float(audio.get("bass", 0.0))
	var mid := float(audio.get("mid", 0.0))
	var high := float(audio.get("high", 0.0))
	var lead := float(audio.get("lead", 0.0))

	# Continuous morph weights across the 4 acts (0..18, 18..38, 38..56, 56..72)
	var w_act1 := 1.0 - smoothstep(16.0, 20.0, t)
	var w_act2 := smoothstep(16.0, 20.0, t) * (1.0 - smoothstep(36.0, 40.0, t))
	var w_act3 := smoothstep(36.0, 40.0, t) * (1.0 - smoothstep(54.0, 58.0, t))
	var w_act4 := smoothstep(54.0, 58.0, t)

	var mm := multimesh
	var core_center := Vector3(0.0, 6.5, 0.0)
	var burst := 1.0 + kick * 0.42 + lead * 0.25

	for i in range(INSTANCE_COUNT):
		var s := _seeds[i]
		var ang0 := _angles[i]
		var r0 := _radii[i]
		var fi := float(i) / float(INSTANCE_COUNT)

		var pos := Vector3.ZERO

		# Formation 1: Quantum Double-Helix + Spiral Galaxy
		if w_act1 > 0.001:
			var strand := 0.0 if (i % 2 == 0) else PI
			var h_ang := fi * TAU * 7.0 + t * 0.65 + strand
			var h_r := 4.5 + sin(fi * PI) * 9.5 + bass * 1.8 * sin(s * TAU + t * 2.0)
			var h_y := 1.5 + fi * 14.0 + cos(h_ang * 2.0 + t) * 1.2
			var p1 := Vector3(cos(h_ang) * h_r, h_y, sin(h_ang) * h_r)
			pos += p1 * w_act1

		# Formation 2: Hyper-Lattice 3D Wave Matrix
		if w_act2 > 0.001:
			var gc := _grid_coords[i]
			var wave := sin(gc.x * 0.35 + t * 2.8) * cos(gc.z * 0.35 - t * 2.2) * (1.4 + bass * 2.4)
			var p2 := Vector3(gc.x, gc.y + wave, gc.z)
			pos += p2 * w_act2

		# Formation 3: Singularity Accretion Vortex + Supernova Burst
		if w_act3 > 0.001:
			var spin := ang0 + t * (1.4 + (1.0 - fi) * 2.4)
			var funnel_r := (3.2 + fi * 21.0) * (1.0 + kick * 0.28)
			var funnel_y := 6.5 + sin(fi * 14.0 - t * 3.5) * (1.2 + fi * 4.5) * (0.4 + mid)
			var p3 := Vector3(cos(spin) * funnel_r, funnel_y, sin(spin) * funnel_r)
			pos += p3 * w_act3

		# Formation 4: Celestial Lissajous Constellation Dome
		if w_act4 > 0.001:
			var u := fi * TAU * 3.0 + t * 0.32
			var v := s * TAU + t * 0.25
			var lx := sin(u * 2.0 + v) * (12.0 + r0 * 0.35)
			var ly := 8.0 + sin(u * 3.0) * 6.5 + cos(v * 2.0) * 2.2
			var lz := cos(u * 2.0 - v * 0.5) * (12.0 + r0 * 0.35)
			var p4 := Vector3(lx, ly, lz)
			pos += p4 * w_act4

		# Orient prism gently along tangent/motion
		var dir := (pos - core_center).normalized()
		if dir.length_squared() < 0.001:
			dir = Vector3.UP
		var sc := (0.45 + s * 0.85) * burst * (0.85 + 0.45 * sin(t * 3.0 + s * 20.0))
		var basis := Basis.IDENTITY.scaled(Vector3(sc, sc * (1.0 + high * 1.4), sc))
		basis = basis.rotated(Vector3.UP, ang0 + t * (0.8 + s))
		basis = basis.rotated(Vector3.RIGHT, s * PI + t * 0.6)

		mm.set_instance_transform(i, Transform3D(basis, pos))

		# Per-instance HDR neon color (bright > 1.0 triggers Forward+ Bloom!)
		var c_mix := clampf(fi * 0.8 + 0.2 * sin(t * 1.5 + s * TAU), 0.0, 1.0)
		var col := col_a.lerp(col_b, c_mix)
		if s > 0.82:
			col = col.lerp(col_c, 0.65 + 0.35 * high)
		var hdr_boost := 1.15 + kick * 1.35 + mid * 0.65
		mm.set_instance_color(i, Color(col.r * hdr_boost, col.g * hdr_boost, col.b * hdr_boost, 1.0))
