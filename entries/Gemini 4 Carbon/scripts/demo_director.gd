extends Node3D

## ALLOTROPE // C-6 — Master Demoscene Choreography, Audio-Timeline Sync & 3D World Director
## Strictly self-contained inside res://entries/Gemini 4 Carbon/

const ENTRY_BASE := "res://entries/Gemini 4 Carbon"
const TIMELINE_PATH := ENTRY_BASE + "/assets/timeline.json"
const AUDIO_PATH := ENTRY_BASE + "/assets/audio/allotrope_c6.mp3"

const MESH_BUCKYBALL := ENTRY_BASE + "/assets/meshes/buckyball_cage.glb"
const MESH_CATHEDRAL := ENTRY_BASE + "/assets/meshes/nanotube_cathedral.glb"
const MESH_GYRO := ENTRY_BASE + "/assets/meshes/gyro_ring.glb"
const MESH_CRYSTAL := ENTRY_BASE + "/assets/meshes/sp3_crystal_node.glb"

const SHADER_RAYMARCH := ENTRY_BASE + "/shaders/carbon_raymarch.gdshader"
const SHADER_FLOOR := ENTRY_BASE + "/shaders/graphene_floor.gdshader"
const SHADER_MULTIMESH := ENTRY_BASE + "/shaders/crystal_multimesh.gdshader"
const SHADER_SKY := ENTRY_BASE + "/shaders/cosmos_sky.gdshader"
const SHADER_POST := ENTRY_BASE + "/shaders/post_cinematic.gdshader"
const SCRIPT_HUD := ENTRY_BASE + "/scripts/hud_overlay.gd"

const SWARM_COUNT := 3600
const CORE_CENTER := Vector3(0.0, 5.6, 0.0)

# Timeline & Audio State
var timeline_data: Dictionary = {}
var acts: Array = []
var events: Array = []
var envelopes: Dictionary = {}
var env_fps: float = 60.0
var duration_sec: float = 63.75
var bpm: float = 128.0

var demo_time: float = 0.0
var _event_cursor: int = 0
var is_paused: bool = false
var is_freecam: bool = false
var hud_visible: bool = true
var loop_demo: bool = true

# Reactive Envelopes & Transients
var env_sub: float = 0.0
var env_bass: float = 0.0
var env_mid: float = 0.0
var env_high: float = 0.0
var env_rms: float = 0.0

var kick_pulse: float = 0.0
var snare_pulse: float = 0.0
var arp_pulse: float = 0.0
var chord_pulse: float = 0.0
var current_act_id: int = 1
var _last_act_id: int = 0
var _act_banner_timer: float = 3.4

# Scene Nodes & Materials
var audio_player: AudioStreamPlayer
var world_env: WorldEnvironment
var camera: Camera3D
var key_light: DirectionalLight3D
var orb_lights: Array[OmniLight3D] = []
var core_light: OmniLight3D

var core_pivot: Node3D
var raymarch_mesh_inst: MeshInstance3D
var buckyball_node: Node3D
var cathedral_node: Node3D
var gyro_rings: Array[Node3D] = []
var floor_mesh_inst: MeshInstance3D
var swarm_mmi: MultiMeshInstance3D
var embers_particles: GPUParticles3D

var post_layer: CanvasLayer
var post_rect: ColorRect
var hud_layer: CanvasLayer
var hud_control: Control

var mat_raymarch: ShaderMaterial
var mat_floor: ShaderMaterial
var mat_multimesh: ShaderMaterial
var mat_sky: ShaderMaterial
var mat_post: ShaderMaterial

# Precomputed 4-Act Allotrope Target Formations for 3600 Crystals
var _form_graphene: PackedVector3Array = PackedVector3Array()
var _form_nanotube: PackedVector3Array = PackedVector3Array()
var _form_vortex: PackedVector3Array = PackedVector3Array()
var _form_diamond: PackedVector3Array = PackedVector3Array()
var _live_crystal_pos: PackedVector3Array = PackedVector3Array()
var _inst_phase: PackedFloat32Array = PackedFloat32Array()
var _inst_layer: PackedFloat32Array = PackedFloat32Array()

# Camera Director & Free-Cam State
var _cam_pos_smooth: Vector3 = Vector3(0.0, 3.2, 16.0)
var _cam_look_smooth: Vector3 = CORE_CENTER
var _shot_cut_offset: Vector3 = Vector3.ZERO
var _free_yaw: float = 0.0
var _free_pitch: float = -0.15
var _rmb_held: bool = false
var _headless_mode: bool = false


func _ready() -> void:
	_headless_mode = (DisplayServer.get_name() == "headless")
	_load_timeline()
	_precompute_allotrope_formations()
	_build_environment_and_lights()
	_build_architecture_and_core()
	_build_crystal_multimesh()
	_build_atmospheric_particles()
	_build_camera()
	_build_post_and_hud()
	_build_audio()
	_apply_frame(0.016)


func _load_timeline() -> void:
	if FileAccess.file_exists(TIMELINE_PATH):
		var raw := FileAccess.get_file_as_string(TIMELINE_PATH)
		var parsed: Variant = JSON.parse_string(raw)
		if typeof(parsed) == TYPE_DICTIONARY:
			timeline_data = parsed
			acts = timeline_data.get("acts", [])
			events = timeline_data.get("events", [])
			envelopes = timeline_data.get("envelopes", {})
			env_fps = float(envelopes.get("fps", 60.0))
			duration_sec = float(timeline_data.get("duration_sec", 63.75))
			bpm = float(timeline_data.get("bpm", 128.0))


func _precompute_allotrope_formations() -> void:
	_form_graphene.resize(SWARM_COUNT)
	_form_nanotube.resize(SWARM_COUNT)
	_form_vortex.resize(SWARM_COUNT)
	_form_diamond.resize(SWARM_COUNT)
	_live_crystal_pos.resize(SWARM_COUNT)
	_inst_phase.resize(SWARM_COUNT)
	_inst_layer.resize(SWARM_COUNT)

	var golden_angle := PI * (3.0 - sqrt(5.0))

	# Prebuild exact sp3 Diamond-Cubic unit cell basis (8 atoms per cubic unit cell!)
	var diamond_basis: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.5, 0.5, 0.0),
		Vector3(0.5, 0.0, 0.5),
		Vector3(0.0, 0.5, 0.5),
		Vector3(0.25, 0.25, 0.25),
		Vector3(0.75, 0.75, 0.25),
		Vector3(0.75, 0.25, 0.75),
		Vector3(0.25, 0.75, 0.75),
	]

	var cols := 60
	for i in range(SWARM_COUNT):
		var fi := float(i)
		var norm_i := fi / float(SWARM_COUNT)
		_inst_phase[i] = fmod(fi * 0.6180339887, 1.0)
		_inst_layer[i] = float(i % 6) / 5.0

		# 1. ACT I — sp2 Hexagonal Honeycomb Sheet (with 2-atom graphene basis removing every 3rd hex center!)
		var gx := i % cols
		var gz := int(i / cols)
		var sheet := 0 if (i < 2700) else 1
		if sheet == 0:
			var row := int(i / 54)
			var col := i % 54
			var x_off := (float(col) - 26.5) * 0.58 + (0.29 if (row % 2 == 1) else 0.0)
			var z_off := (float(row) - 24.5) * 0.502
			# Honeycomb vacancy pattern: shift every 3rd node slightly into bilayer pi-orbital
			var y_off := 0.55 + (0.45 if ((col + row) % 3 == 0) else 0.0)
			_form_graphene[i] = Vector3(x_off, y_off, z_off)
		else:
			# Rising spiral pi-electron stream converging toward core
			var s_idx := float(i - 2700) / 900.0
			var ang := s_idx * TAU * 9.0
			var rad := lerpf(13.5, 2.6, s_idx)
			_form_graphene[i] = Vector3(cos(ang) * rad, lerpf(0.8, 10.5, s_idx), sin(ang) * rad)

		# 2. ACT II — Chiral Carbon Nanotube Double-Wall Cylinder & Fibonacci Fullerene Shells
		if i < 2200:
			# Double-walled chiral carbon nanotube columns spiraling around the singularity
			var wall := i % 2
			var h_frac := float(int(i / 2)) / 1100.0
			var chiral_ang := h_frac * TAU * 14.0 + float(wall) * PI + (fi * 0.21)
			var tube_r := (5.2 if wall == 0 else 8.4) + 0.55 * sin(h_frac * TAU * 3.0)
			var ty := lerpf(0.9, 13.8, h_frac)
			_form_nanotube[i] = Vector3(cos(chiral_ang) * tube_r, ty, sin(chiral_ang) * tube_r)
		else:
			# Concentric spherical Fullerene orbital shells around CORE_CENTER
			var s_i := i - 2200
			var s_n := 1400.0
			var y_sph := 1.0 - (float(s_i) / (s_n - 1.0)) * 2.0
			var r_xy := sqrt(maxf(0.0, 1.0 - y_sph * y_sph))
			var theta := golden_angle * float(s_i)
			var shell_r := 3.65 if (s_i % 2 == 0) else 11.6
			_form_nanotube[i] = CORE_CENTER + Vector3(cos(theta) * r_xy, y_sph, sin(theta) * r_xy) * shell_r

		# 3. ACT III — Trefoil / Torus-Knot Relativistic Accelerator Vortex
		var u := norm_i * TAU * 12.0
		var p_knot := 2.0
		var q_knot := 3.0
		var r_major := 9.2 + 3.2 * cos(q_knot * u)
		var kx := r_major * cos(p_knot * u)
		var kz := r_major * sin(p_knot * u)
		var ky := 6.0 + 3.6 * sin(q_knot * u)
		# Tube thickness around the knot centerline
		var tube_ang := fi * 2.39996
		var tube_rad := 0.85 + 0.75 * float(i % 5) / 4.0
		_form_vortex[i] = Vector3(
			kx + cos(tube_ang) * tube_rad,
			ky + sin(tube_ang) * tube_rad * 0.8,
			kz + sin(tube_ang + 1.2) * tube_rad
		)

		# 4. ACT IV — Sacred 3D sp3 Diamond-Cubic Superlattice (450 unit cells * 8 basis atoms = 3600!)
		var cell_idx := int(i / 8)
		var basis_idx := i % 8
		# Arrange 450 cells in a 9 x 5 x 10 centered crystal block
		var cx := (cell_idx % 9) - 4
		var cy := (int(cell_idx / 9) % 5) - 2
		var cz := (int(cell_idx / 45) % 10) - 4
		var lattice_a := 2.05
		var local_pt := (Vector3(float(cx), float(cy), float(cz)) + diamond_basis[basis_idx] - Vector3(0.35, 0.35, 0.35)) * lattice_a
		# Carve hollow spherical sanctuary in the very middle so raymarch core gleams inside!
		if local_pt.length() < 3.6:
			local_pt = local_pt.normalized() * (3.8 + local_pt.length() * 0.35)
		_form_diamond[i] = CORE_CENTER + local_pt + Vector3(0.0, 0.8, 0.0)


func _build_environment_and_lights() -> void:
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"

	var env := Environment.new()
	var sky := Sky.new()
	mat_sky = ShaderMaterial.new()
	mat_sky.shader = load(SHADER_SKY) as Shader
	sky.sky_material = mat_sky
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	sky.radiance_size = Sky.RADIANCE_SIZE_256

	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.85
	env.ambient_light_energy = 0.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.08
	env.tonemap_white = 6.0

	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_intensity = 0.85
	env.glow_strength = 1.05
	env.glow_bloom = 0.14
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.set_glow_level(1, 1.0)
	env.set_glow_level(2, 0.8)
	env.set_glow_level(4, 0.5)

	if not _headless_mode:
		env.ssr_enabled = true
		env.ssr_max_steps = 48
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.014
		env.volumetric_fog_albedo = Color(0.08, 0.22, 0.34)
		env.volumetric_fog_emission = Color(0.02, 0.06, 0.10)
		env.volumetric_fog_emission_energy = 0.45
		env.volumetric_fog_anisotropy = 0.55

	world_env.environment = env
	add_child(world_env)

	# Key Directional Rim Light
	key_light = DirectionalLight3D.new()
	key_light.name = "KeyDirectionalLight"
	key_light.light_color = Color(0.78, 0.92, 1.0)
	key_light.light_energy = 1.35
	key_light.shadow_enabled = not _headless_mode
	key_light.rotation_degrees = Vector3(-38.0, 32.0, 0.0)
	add_child(key_light)

	# Central Singularity OmniLight
	core_light = OmniLight3D.new()
	core_light.name = "CorePulseLight"
	core_light.position = CORE_CENTER
	core_light.omni_range = 28.0
	core_light.omni_attenuation = 1.2
	core_light.light_color = Color(0.10, 0.88, 1.0)
	core_light.light_energy = 4.0
	add_child(core_light)

	# 4 Orbiting Accent Lights
	var light_cols: Array[Color] = [
		Color(0.06, 0.90, 1.0),
		Color(1.0, 0.50, 0.14),
		Color(0.28, 0.58, 1.0),
		Color(1.0, 0.28, 0.48),
	]
	for i in range(4):
		var ol := OmniLight3D.new()
		ol.name = "OrbitLight_%d" % i
		ol.omni_range = 22.0
		ol.omni_attenuation = 1.15
		ol.light_color = light_cols[i]
		ol.light_energy = 2.6
		add_child(ol)
		orb_lights.append(ol)


func _instantiate_glb(path: String, node_name: String) -> Node3D:
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is PackedScene:
			var inst := (res as PackedScene).instantiate()
			if inst is Node3D:
				inst.name = node_name
				return inst as Node3D
	var fallback := Node3D.new()
	fallback.name = node_name
	return fallback


func _extract_first_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return (node as MeshInstance3D).mesh
	for child in node.get_children():
		var found := _extract_first_mesh(child)
		if found != null:
			return found
	return null


func _build_architecture_and_core() -> void:
	# 1. Subdivided Hexagonal Graphene Acoustic Floor
	floor_mesh_inst = MeshInstance3D.new()
	floor_mesh_inst.name = "GrapheneFloor"
	var plane := PlaneMesh.new()
	plane.size = Vector2(92.0, 92.0)
	plane.subdivide_width = 128
	plane.subdivide_depth = 128
	mat_floor = ShaderMaterial.new()
	mat_floor.shader = load(SHADER_FLOOR) as Shader
	plane.material = mat_floor
	floor_mesh_inst.mesh = plane
	add_child(floor_mesh_inst)

	# 2. Blender 12-Pillar Nanotube Cathedral Amphitheater
	cathedral_node = _instantiate_glb(MESH_CATHEDRAL, "NanotubeCathedral")
	add_child(cathedral_node)

	# 3. Elevated Carbon Singularity Core Pivot
	core_pivot = Node3D.new()
	core_pivot.name = "SingularityCorePivot"
	core_pivot.position = CORE_CENTER
	add_child(core_pivot)

	# SDF Raymarched Morphing Core inside bounding BoxMesh
	raymarch_mesh_inst = MeshInstance3D.new()
	raymarch_mesh_inst.name = "RaymarchCarbonCore"
	var box := BoxMesh.new()
	box.size = Vector3(6.2, 6.2, 6.2)
	mat_raymarch = ShaderMaterial.new()
	mat_raymarch.shader = load(SHADER_RAYMARCH) as Shader
	box.material = mat_raymarch
	raymarch_mesh_inst.mesh = box
	raymarch_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_pivot.add_child(raymarch_mesh_inst)

	# Blender Truncated Icosahedron C60 Buckyball Cage enveloping the SDF core
	buckyball_node = _instantiate_glb(MESH_BUCKYBALL, "BuckyballC60Cage")
	core_pivot.add_child(buckyball_node)

	# 3 Nested Blender Hex-Truss Gimbal Gyroscope Rings
	var ring_scales := [0.76, 1.04, 1.34]
	for idx in range(3):
		var ring := _instantiate_glb(MESH_GYRO, "GyroRing_%d" % idx)
		ring.scale = Vector3.ONE * ring_scales[idx]
		core_pivot.add_child(ring)
		gyro_rings.append(ring)


func _build_crystal_multimesh() -> void:
	swarm_mmi = MultiMeshInstance3D.new()
	swarm_mmi.name = "CarbonCrystalSwarm"

	var crystal_mesh: Mesh = null
	if ResourceLoader.exists(MESH_CRYSTAL):
		var packed := load(MESH_CRYSTAL)
		if packed is PackedScene:
			var temp_node := (packed as PackedScene).instantiate()
			crystal_mesh = _extract_first_mesh(temp_node)
			temp_node.free()

	if crystal_mesh == null:
		var fallback_prism := CylinderMesh.new()
		fallback_prism.top_radius = 0.0
		fallback_prism.bottom_radius = 0.25
		fallback_prism.height = 0.5
		fallback_prism.radial_segments = 6
		crystal_mesh = fallback_prism
	else:
		crystal_mesh = crystal_mesh.duplicate() as Mesh

	mat_multimesh = ShaderMaterial.new()
	mat_multimesh.shader = load(SHADER_MULTIMESH) as Shader
	for s_idx in range(crystal_mesh.get_surface_count()):
		crystal_mesh.surface_set_material(s_idx, mat_multimesh)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = crystal_mesh
	mm.instance_count = SWARM_COUNT

	swarm_mmi.multimesh = mm
	swarm_mmi.custom_aabb = AABB(Vector3(-45.0, -5.0, -45.0), Vector3(90.0, 40.0, 90.0))
	add_child(swarm_mmi)


func _build_atmospheric_particles() -> void:
	if _headless_mode:
		return
	embers_particles = GPUParticles3D.new()
	embers_particles.name = "CarbonEmbers"
	embers_particles.position = Vector3(0.0, 6.0, 0.0)
	embers_particles.amount = 320
	embers_particles.lifetime = 5.5
	embers_particles.visibility_aabb = AABB(Vector3(-30.0, -8.0, -30.0), Vector3(60.0, 26.0, 60.0))

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(22.0, 6.0, 22.0)
	pmat.gravity = Vector3(0.0, 0.55, 0.0)
	pmat.initial_velocity_min = 0.3
	pmat.initial_velocity_max = 1.4
	pmat.scale_min = 0.4
	pmat.scale_max = 1.3
	embers_particles.process_material = pmat

	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.09)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_color = Color(0.25, 0.90, 1.0, 0.65)
	quad.material = smat
	embers_particles.draw_pass_1 = quad
	add_child(embers_particles)


func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "DirectorCamera"
	camera.fov = 62.0
	camera.near = 0.08
	camera.far = 220.0
	camera.position = _cam_pos_smooth
	add_child(camera)
	camera.look_at(_cam_look_smooth, Vector3.UP)


func _build_post_and_hud() -> void:
	post_layer = CanvasLayer.new()
	post_layer.name = "PostFXLayer"
	post_layer.layer = 5
	add_child(post_layer)

	post_rect = ColorRect.new()
	post_rect.name = "AnamorphicPostFX"
	post_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat_post = ShaderMaterial.new()
	mat_post.shader = load(SHADER_POST) as Shader
	post_rect.material = mat_post
	post_layer.add_child(post_rect)

	hud_layer = CanvasLayer.new()
	hud_layer.name = "HUDLayer"
	hud_layer.layer = 20
	add_child(hud_layer)

	var hud_script := load(SCRIPT_HUD) as GDScript
	hud_control = hud_script.new() as Control
	hud_control.name = "DemosceneHUD"
	hud_layer.add_child(hud_control)


func _build_audio() -> void:
	audio_player = AudioStreamPlayer.new()
	audio_player.name = "SoundtrackPlayer"
	if ResourceLoader.exists(AUDIO_PATH):
		var stream := load(AUDIO_PATH) as AudioStream
		if stream != null:
			audio_player.stream = stream
	add_child(audio_player)
	if not _headless_mode and audio_player.stream != null:
		audio_player.play(0.0)


func _exit_tree() -> void:
	if audio_player:
		audio_player.stop()
		audio_player.stream = null


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var kc: Key = (event as InputEventKey).keycode
		match kc:
			KEY_1:
				jump_to_act(1)
			KEY_2:
				jump_to_act(2)
			KEY_3:
				jump_to_act(3)
			KEY_4:
				jump_to_act(4)
			KEY_SPACE:
				toggle_pause()
			KEY_C:
				toggle_freecam()
			KEY_H:
				toggle_hud()
			KEY_R:
				seek_to(0.0)

	if is_freecam:
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
			_rmb_held = (event as InputEventMouseButton).pressed
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _rmb_held else Input.MOUSE_MODE_VISIBLE
		elif event is InputEventMouseMotion and _rmb_held:
			var rel: Vector2 = (event as InputEventMouseMotion).relative
			_free_yaw -= rel.x * 0.0032
			_free_pitch = clampf(_free_pitch - rel.y * 0.0032, -1.45, 1.45)


func toggle_pause() -> void:
	is_paused = not is_paused
	if audio_player and audio_player.stream != null:
		audio_player.stream_paused = is_paused


func toggle_freecam() -> void:
	is_freecam = not is_freecam
	if is_freecam and camera:
		var euler := camera.global_transform.basis.get_euler()
		_free_pitch = euler.x
		_free_yaw = euler.y
	else:
		_rmb_held = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func toggle_hud() -> void:
	hud_visible = not hud_visible
	if hud_layer:
		hud_layer.visible = hud_visible


func jump_to_act(act_num: int) -> void:
	for a in acts:
		if int(a.get("id", 0)) == act_num:
			seek_to(float(a.get("start", 0.0)))
			return
	var fallback_starts := [0.0, 15.0, 30.0, 48.75]
	var idx := clampi(act_num - 1, 0, 3)
	seek_to(fallback_starts[idx])


func seek_to(target_sec: float) -> void:
	demo_time = clampf(target_sec, 0.0, duration_sec)
	# Reposition event cursor cleanly
	_event_cursor = 0
	while _event_cursor < events.size() and float(events[_event_cursor].get("time", 0.0)) < demo_time:
		_event_cursor += 1
	if not _headless_mode and audio_player and audio_player.stream != null:
		if not audio_player.playing:
			audio_player.play(demo_time)
		else:
			audio_player.seek(demo_time)
		audio_player.stream_paused = is_paused
	_last_act_id = 0
	_apply_frame(0.016)


func get_current_act_id() -> int:
	return current_act_id


func get_crystal_position(idx: int) -> Vector3:
	if idx >= 0 and idx < _live_crystal_pos.size():
		return _live_crystal_pos[idx]
	return Vector3.ZERO


func _process(delta: float) -> void:
	if is_paused:
		if is_freecam:
			_update_freecam(delta)
		_update_hud_telemetry(delta)
		return

	_advance_clock(delta)
	_apply_frame(delta)


func step_demo(dt: float) -> void:
	## Deterministic simulation step helper used by headless tests.
	demo_time = clampf(demo_time + dt, 0.0, duration_sec)
	_apply_frame(dt)


func _advance_clock(delta: float) -> void:
	if not _headless_mode and audio_player and audio_player.stream != null and audio_player.playing:
		var pos := audio_player.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
		pos = maxf(0.0, pos)
		# Guard against momentary driver jitter right after seek
		if absf(pos - demo_time) < 0.35 or pos > demo_time:
			demo_time = pos
		else:
			demo_time += delta
	else:
		demo_time += delta

	if demo_time >= duration_sec:
		if loop_demo:
			seek_to(0.0)
		else:
			demo_time = duration_sec


func _sample_envelope(key: String, t: float) -> float:
	var arr: Array = envelopes.get(key, [])
	if arr.is_empty():
		return 0.35 + 0.25 * sin(t * 4.0)
	var f_idx := clampf(t * env_fps, 0.0, float(arr.size() - 1))
	var i0 := int(floor(f_idx))
	var i1 := mini(i0 + 1, arr.size() - 1)
	var frac := f_idx - float(i0)
	return lerpf(float(arr[i0]), float(arr[i1]), frac)


func _consume_sync_events() -> void:
	while _event_cursor < events.size():
		var ev: Dictionary = events[_event_cursor]
		var ev_t := float(ev.get("time", 0.0))
		if ev_t > demo_time:
			break
		var ev_type := str(ev.get("type", ""))
		var inten := float(ev.get("intensity", 1.0))
		match ev_type:
			"kick":
				kick_pulse = maxf(kick_pulse, inten)
			"snare":
				snare_pulse = maxf(snare_pulse, inten)
				# Subtle camera angle micro-impulse on heavy snares in Act III
				if current_act_id == 3:
					_shot_cut_offset = Vector3(
						sin(demo_time * 17.0) * 1.1,
						cos(demo_time * 13.0) * 0.65,
						sin(demo_time * 23.0) * 1.1
					)
			"arp":
				arp_pulse = maxf(arp_pulse, inten)
			"chord", "finale":
				chord_pulse = maxf(chord_pulse, inten)
		_event_cursor += 1


func _resolve_act() -> Dictionary:
	for a in acts:
		var s := float(a.get("start", 0.0))
		var e := float(a.get("end", duration_sec))
		if demo_time >= s and demo_time < e:
			return a
	if not acts.is_empty():
		return acts[acts.size() - 1]
	return {"id": 1, "name": "ACT I // GRAPHENE HORIZON", "subtitle": "sp2 Hexagonal Emergence", "start": 0.0, "end": duration_sec}


func _apply_frame(delta: float) -> void:
	# Decay beat transients smoothly
	kick_pulse = move_toward(kick_pulse, 0.0, delta * 4.2)
	snare_pulse = move_toward(snare_pulse, 0.0, delta * 5.0)
	arp_pulse = move_toward(arp_pulse, 0.0, delta * 6.5)
	chord_pulse = move_toward(chord_pulse, 0.0, delta * 1.8)
	_shot_cut_offset = _shot_cut_offset.lerp(Vector3.ZERO, clampf(delta * 4.5, 0.0, 1.0))

	env_sub = _sample_envelope("sub", demo_time)
	env_bass = _sample_envelope("bass", demo_time)
	env_mid = _sample_envelope("mid", demo_time)
	env_high = _sample_envelope("high", demo_time)
	env_rms = _sample_envelope("rms", demo_time)

	_consume_sync_events()

	var act_dict := _resolve_act()
	current_act_id = int(act_dict.get("id", 1))
	if current_act_id != _last_act_id:
		_last_act_id = current_act_id
		_act_banner_timer = 3.6
	else:
		_act_banner_timer = maxf(0.0, _act_banner_timer - delta)

	_update_core_and_shaders(delta)
	_update_multimesh_swarm()
	_update_lights()
	if is_freecam:
		_update_freecam(delta)
	else:
		_update_director_camera(delta)
	_update_hud_telemetry(delta, act_dict)


func _compute_morph_parameter() -> float:
	# Continuous morph across [0.0 .. 2.0]:
	# Act I (0..15s): 0.0 -> 0.55
	# Act II (15..30s): 0.55 -> 1.25 (Gyroid Fullerene climax)
	# Act III (30..48.75s): 1.25 -> 2.0 (sp3 Diamond-Schwarz Lattice)
	# Act IV (48.75..63.75s): 2.0 -> 1.65 + harmonic breath
	if demo_time < 15.0:
		return smoothstep(2.0, 15.0, demo_time) * 0.55
	elif demo_time < 30.0:
		return lerpf(0.55, 1.25, smoothstep(15.0, 28.0, demo_time))
	elif demo_time < 48.75:
		return lerpf(1.25, 2.0, smoothstep(30.0, 38.0, demo_time))
	else:
		return 2.0 - 0.35 * smoothstep(52.0, 62.0, demo_time)


func _update_core_and_shaders(delta: float) -> void:
	var morph := _compute_morph_parameter()

	# Act-specific color palette shift:
	# Act I: Ice Cyan & Deep Copper -> Act II: Electric Cyan & Plasma Amber -> Act III: Neon Cyan-Violet & Solar Gold -> Act IV: Diamond White-Cyan & Pure Gold
	var col_a := Color(0.06, 0.88, 1.0)
	var col_b := Color(1.0, 0.48, 0.12)
	if current_act_id == 3:
		col_a = Color(0.14, 0.94, 1.0).lerp(Color(0.65, 0.32, 1.0), 0.35 + 0.35 * sin(demo_time * 0.8))
		col_b = Color(1.0, 0.36, 0.22)
	elif current_act_id == 4:
		col_a = Color(0.35, 0.95, 1.0)
		col_b = Color(1.0, 0.74, 0.24)

	if mat_raymarch:
		mat_raymarch.set_shader_parameter("u_time", demo_time)
		mat_raymarch.set_shader_parameter("u_morph", morph)
		mat_raymarch.set_shader_parameter("u_bass", env_bass)
		mat_raymarch.set_shader_parameter("u_mid", env_mid)
		mat_raymarch.set_shader_parameter("u_high", env_high)
		mat_raymarch.set_shader_parameter("u_kick", kick_pulse)
		mat_raymarch.set_shader_parameter("u_accent_a", col_a)
		mat_raymarch.set_shader_parameter("u_accent_b", col_b)

	if mat_floor:
		mat_floor.set_shader_parameter("u_time", demo_time)
		mat_floor.set_shader_parameter("u_bass", env_bass)
		mat_floor.set_shader_parameter("u_mid", env_mid)
		mat_floor.set_shader_parameter("u_high", env_high)
		mat_floor.set_shader_parameter("u_kick", kick_pulse)
		mat_floor.set_shader_parameter("u_color_primary", col_a)
		mat_floor.set_shader_parameter("u_color_secondary", col_b)

	if mat_multimesh:
		mat_multimesh.set_shader_parameter("u_time", demo_time)
		mat_multimesh.set_shader_parameter("u_high", env_high)
		mat_multimesh.set_shader_parameter("u_kick", kick_pulse)

	if mat_sky:
		mat_sky.set_shader_parameter("u_time", demo_time)
		mat_sky.set_shader_parameter("u_bass", env_bass)
		mat_sky.set_shader_parameter("u_high", env_high)

	if mat_post:
		var aberr := 0.0012 + 0.0045 * snare_pulse + 0.0028 * kick_pulse
		var flash := clampf(snare_pulse * 0.45 + chord_pulse * 0.25, 0.0, 0.85)
		mat_post.set_shader_parameter("u_time", demo_time)
		mat_post.set_shader_parameter("u_aberration", aberr)
		mat_post.set_shader_parameter("u_flash", flash)

	# Animate Core Pivot, Buckyball C60 Cage & 3-Axis Gimbal Rings
	if core_pivot:
		core_pivot.position = CORE_CENTER + Vector3(0.0, sin(demo_time * 1.4) * 0.28, 0.0)

	if buckyball_node:
		var rot_speed := 0.28 + 0.45 * env_mid
		buckyball_node.rotate_y(delta * rot_speed)
		buckyball_node.rotate_x(delta * rot_speed * 0.61)
		# Breathe C60 cage scale: tight in Act I, expands in Act II/III to frame the SDF Gyroid/Diamond core!
		var target_c60_scale := 0.88
		if current_act_id == 2:
			target_c60_scale = 1.18 + 0.10 * env_bass + 0.08 * kick_pulse
		elif current_act_id == 3:
			target_c60_scale = 1.42 + 0.14 * kick_pulse
		elif current_act_id == 4:
			target_c60_scale = lerpf(1.32, 0.95, smoothstep(50.0, 62.0, demo_time))
		buckyball_node.scale = buckyball_node.scale.lerp(Vector3.ONE * target_c60_scale, clampf(delta * 4.0, 0.0, 1.0))

	for idx in range(gyro_rings.size()):
		var ring := gyro_rings[idx]
		var boost := 1.0 + 1.8 * env_bass + 1.5 * kick_pulse
		if idx == 0:
			ring.rotate_x(delta * 0.85 * boost)
			ring.rotate_y(delta * 0.42)
		elif idx == 1:
			ring.rotate_y(delta * -0.72 * boost)
			ring.rotate_z(delta * 0.54)
		else:
			ring.rotate_z(delta * 0.64 * boost)
			ring.rotate_x(delta * -0.35)


func _update_multimesh_swarm() -> void:
	if swarm_mmi == null or swarm_mmi.multimesh == null:
		return
	var mm := swarm_mmi.multimesh

	# Compute smooth cross-act blend weights w0 (Graphene), w1 (Nanotube), w2 (Vortex), w3 (Diamond)
	var t := demo_time
	var blend_12 := smoothstep(13.2, 17.5, t)
	var blend_23 := smoothstep(28.2, 32.2, t)
	var blend_34 := smoothstep(47.0, 51.5, t)
	var outro_implode := smoothstep(59.8, 63.4, t)

	var rot_global := demo_time * (0.22 + 0.18 * blend_23)
	var cg := cos(rot_global)
	var sg := sin(rot_global)

	var col_cyan := Color(0.08, 0.90, 1.0)
	var col_amber := Color(1.0, 0.50, 0.14)
	var col_violet := Color(0.55, 0.30, 1.0)
	var col_gold := Color(1.0, 0.82, 0.34)

	for i in range(SWARM_COUNT):
		var ph := _inst_phase[i]
		var lay := _inst_layer[i]

		# Stagger morph per atom phase for sweeping crystallization wave!
		var lag := ph * 0.22
		var b1 := clampf((blend_12 - lag) / 0.78, 0.0, 1.0)
		var b2 := clampf((blend_23 - lag) / 0.78, 0.0, 1.0)
		var b3 := clampf((blend_34 - lag) / 0.78, 0.0, 1.0)

		var pos := _form_graphene[i].lerp(_form_nanotube[i], b1)
		pos = pos.lerp(_form_vortex[i], b2)
		pos = pos.lerp(_form_diamond[i], b3)

		# Global orbital rotation around Y axis centered at origin
		var rx := pos.x * cg - pos.z * sg
		var rz := pos.x * sg + pos.z * cg
		pos.x = rx
		pos.z = rz

		# Audio-reactive displacement per act
		var radial_from_core := pos - CORE_CENTER
		var dist_core := maxf(radial_from_core.length(), 0.001)
		var dir_core := radial_from_core / dist_core

		# Acoustic wave & beat shockwave breathing
		var wave := sin(dist_core * 0.85 - demo_time * 5.5 + ph * TAU)
		pos.y += wave * (0.16 + 0.28 * env_bass) * (1.0 - 0.5 * b3)
		pos += dir_core * (kick_pulse * 0.55 * (0.4 + 0.6 * b2) + snare_pulse * 0.35 * sin(ph * TAU * 3.0))

		if outro_implode > 0.001:
			pos = pos.lerp(CORE_CENTER + dir_core * 2.2, outro_implode * 0.72)

		# Dynamic crystal orientation aligned toward tangent/core with harmonic spin
		var spin := demo_time * (1.4 + lay * 1.2) + ph * TAU
		var scale_s := (0.58 + 0.48 * lay) * (1.0 + 0.35 * kick_pulse + 0.25 * env_high * sin(spin))
		var basis := Basis.from_euler(Vector3(spin * 0.7, spin, ph * PI)) * scale_s

		_live_crystal_pos[i] = pos
		mm.set_instance_transform(i, Transform3D(basis, pos))

		# Per-instance allotrope color & energy
		var energy := clampf(0.25 + env_bass * (1.0 - lay) + env_high * lay + arp_pulse * 0.45, 0.0, 1.6)
		var base_c := col_cyan.lerp(col_amber, ph * 0.75 + 0.25 * env_mid)
		if b2 > 0.01 and b3 < 0.99:
			base_c = base_c.lerp(col_violet.lerp(col_cyan, lay), b2 * (1.0 - b3) * 0.65)
		if b3 > 0.01:
			base_c = base_c.lerp(col_cyan.lerp(col_gold, lay), b3 * 0.75)

		mm.set_instance_color(i, base_c)
		mm.set_instance_custom_data(i, Color(lay, energy, ph, b2))


func _update_lights() -> void:
	if core_light:
		core_light.light_energy = 3.2 + 4.5 * env_bass + 5.0 * kick_pulse + 2.5 * chord_pulse
		core_light.light_color = Color(0.10, 0.90, 1.0).lerp(Color(1.0, 0.58, 0.18), 0.35 + 0.45 * snare_pulse)

	for i in range(orb_lights.size()):
		var ol := orb_lights[i]
		var ang := demo_time * (0.55 + 0.15 * float(i)) + float(i) * (TAU / 4.0)
		var rad := 12.5 + 3.5 * sin(demo_time * 0.7 + float(i))
		var ly := 3.5 + 4.5 * (0.5 + 0.5 * sin(demo_time * 0.9 + float(i) * 1.7))
		ol.position = Vector3(cos(ang) * rad, ly, sin(ang) * rad)
		ol.light_energy = 2.0 + 3.2 * env_mid + 2.5 * arp_pulse


func _update_director_camera(delta: float) -> void:
	if camera == null:
		return

	var target_pos := Vector3(0.0, 3.5, 16.0)
	var target_look := CORE_CENTER
	var target_fov := 62.0
	var smooth_speed := 3.2

	var t := demo_time
	if t < 7.5:
		# Shot 1: Low atmospheric graphene horizon glide toward awakening core
		var f := t / 7.5
		var ang := lerpf(-0.35, 0.35, f)
		var rad := lerpf(21.5, 14.2, f)
		target_pos = Vector3(sin(ang) * rad, lerpf(1.45, 3.2, f), cos(ang) * rad)
		target_look = Vector3(0.0, lerpf(2.2, 5.4, f), 0.0)
		target_fov = 58.0
	elif t < 15.0:
		# Shot 2: Rising orbital reveal framing cathedral pillars + awakening C60
		var f := (t - 7.5) / 7.5
		var ang := 0.35 + f * 1.35
		var rad := lerpf(15.5, 11.8, f)
		target_pos = Vector3(sin(ang) * rad, lerpf(3.2, 7.6, f), cos(ang) * rad)
		target_look = CORE_CENTER
		target_fov = 62.0
	elif t < 22.5:
		# Shot 3 (Act II): Intimate macro orbit around Raymarched Gyroid & Buckyball C60
		var f := (t - 15.0) / 7.5
		var ang := 1.7 + f * 1.9
		var rad := lerpf(8.8, 7.2, sin(f * PI))
		target_pos = CORE_CENTER + Vector3(sin(ang) * rad, lerpf(-1.2, 1.8, f), cos(ang) * rad)
		target_look = CORE_CENTER
		target_fov = 56.0
		smooth_speed = 4.2
	elif t < 30.0:
		# Shot 4 (Act II build): Dramatic high crane looking diagonally down through cathedral crown
		var f := (t - 22.5) / 7.5
		var ang := 3.6 + f * 1.5
		var rad := lerpf(12.5, 16.5, f)
		target_pos = Vector3(sin(ang) * rad, lerpf(11.5, 15.2, f), cos(ang) * rad)
		target_look = CORE_CENTER + Vector3(0.0, -0.8, 0.0)
		target_fov = lerpf(64.0, 72.0, f)
	elif t < 39.375:
		# Shot 5 (Act III DROP!): High-energy dynamic sweeping orbit through the 3600x Trefoil Vortex!
		var f := (t - 30.0) / 9.375
		var ang := demo_time * 0.68
		var rad := 12.2 + 2.8 * cos(f * TAU)
		target_pos = Vector3(sin(ang) * rad, 5.2 + 3.4 * sin(f * TAU * 1.5), cos(ang) * rad) + _shot_cut_offset
		target_look = CORE_CENTER + _shot_cut_offset * 0.25
		target_fov = 68.0
		smooth_speed = 5.5
	elif t < 48.75:
		# Shot 6 (Act III Climax): Low heroic upward angle + near-zenith symmetry sweep
		var f := (t - 39.375) / 9.375
		if f < 0.55:
			var sf := f / 0.55
			var ang := -demo_time * 0.55
			target_pos = Vector3(sin(ang) * 9.6, lerpf(1.6, 4.2, sf), cos(ang) * 9.6) + _shot_cut_offset
			target_look = CORE_CENTER + Vector3(0.0, 0.6, 0.0)
			target_fov = 72.0
		else:
			var sf := (f - 0.55) / 0.45
			var ang := demo_time * 0.4
			target_pos = Vector3(sin(ang) * lerpf(5.0, 2.2, sf), lerpf(15.5, 18.2, sf), cos(ang) * lerpf(5.0, 2.2, sf))
			target_look = CORE_CENTER
			target_fov = 66.0
		smooth_speed = 5.0
	elif t < 57.5:
		# Shot 7 (Act IV): Majestic slow orbit around the crystallized 3D sp3 Diamond Superlattice
		var f := (t - 48.75) / 8.75
		var ang := f * 1.45 + 0.4
		var rad := lerpf(15.5, 18.5, f)
		target_pos = Vector3(sin(ang) * rad, lerpf(7.8, 6.2, f), cos(ang) * rad)
		target_look = CORE_CENTER
		target_fov = 60.0
		smooth_speed = 2.8
	else:
		# Shot 8 (Outro): Grand cathedral pull-back into horizon silhouette
		var f := clampf((t - 57.5) / maxf(duration_sec - 57.5, 1.0), 0.0, 1.0)
		target_pos = Vector3(sin(1.85 + f * 0.25) * lerpf(18.5, 25.5, f), lerpf(6.2, 4.2, f), cos(1.85 + f * 0.25) * lerpf(18.5, 25.5, f))
		target_look = CORE_CENTER.lerp(Vector3(0.0, 4.5, 0.0), f)
		target_fov = lerpf(60.0, 52.0, f)
		smooth_speed = 2.4

	var alpha := clampf(delta * smooth_speed, 0.0, 1.0)
	_cam_pos_smooth = _cam_pos_smooth.lerp(target_pos, alpha)
	_cam_look_smooth = _cam_look_smooth.lerp(target_look, clampf(delta * (smooth_speed + 1.5), 0.0, 1.0))

	camera.position = _cam_pos_smooth
	if (_cam_look_smooth - camera.position).length_squared() > 0.001:
		camera.look_at(_cam_look_smooth, Vector3.UP)

	var fov_punch := target_fov + kick_pulse * 2.6 + snare_pulse * 1.4
	camera.fov = lerpf(camera.fov, fov_punch, clampf(delta * 10.0, 0.0, 1.0))


func _update_freecam(delta: float) -> void:
	if camera == null:
		return
	var rot_speed := 1.65
	if Input.is_key_pressed(KEY_LEFT):
		_free_yaw += rot_speed * delta
	if Input.is_key_pressed(KEY_RIGHT):
		_free_yaw -= rot_speed * delta
	if Input.is_key_pressed(KEY_UP):
		_free_pitch = clampf(_free_pitch + rot_speed * delta, -1.45, 1.45)
	if Input.is_key_pressed(KEY_DOWN):
		_free_pitch = clampf(_free_pitch - rot_speed * delta, -1.45, 1.45)

	camera.rotation = Vector3(_free_pitch, _free_yaw, 0.0)

	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		move.z -= 1.0
	if Input.is_key_pressed(KEY_S):
		move.z += 1.0
	if Input.is_key_pressed(KEY_A):
		move.x -= 1.0
	if Input.is_key_pressed(KEY_D):
		move.x += 1.0
	if Input.is_key_pressed(KEY_E):
		move.y += 1.0
	if Input.is_key_pressed(KEY_Q):
		move.y -= 1.0

	if move.length_squared() > 0.0:
		var spd := 18.0 if Input.is_key_pressed(KEY_SHIFT) else 9.0
		camera.position += (camera.global_transform.basis * move.normalized()) * spd * delta
	_cam_pos_smooth = camera.position


func _update_hud_telemetry(delta: float, act_dict: Dictionary = {}) -> void:
	if hud_control == null or not hud_control.has_method("update_telemetry"):
		return
	var ad := act_dict if not act_dict.is_empty() else _resolve_act()
	var banner_a := 0.0
	if _act_banner_timer > 0.0:
		# Smooth fade-in and fade-out over 3.6s
		banner_a = sin(clampf(_act_banner_timer / 3.6, 0.0, 1.0) * PI)
	hud_control.call("update_telemetry", {
		"time": demo_time,
		"duration": duration_sec,
		"bpm": bpm,
		"act_id": current_act_id,
		"act_name": ad.get("name", "ACT I // GRAPHENE HORIZON"),
		"act_subtitle": ad.get("subtitle", "sp2 Hexagonal Emergence"),
		"sub": env_sub,
		"bass": env_bass,
		"mid": env_mid,
		"high": env_high,
		"rms": env_rms,
		"kick": kick_pulse,
		"snare": snare_pulse,
		"paused": is_paused,
		"freecam": is_freecam,
		"banner_alpha": banner_a,
	}, delta)
