extends Node3D

const ENTRY_ROOT := "res://entries/GPT-6 Luna"
const DURATION_SEC := 70.0
const ACT_LENGTH_SEC := 17.5
const SPORE_COUNT := 1800
const SKY_SHADER := preload("res://entries/GPT-6 Luna/shaders/abyss_sky.gdshader")
const CORE_SHADER := preload("res://entries/GPT-6 Luna/shaders/tidal_core.gdshader")
const SPORE_SHADER := preload("res://entries/GPT-6 Luna/shaders/spore_glow.gdshader")
const SCORE := preload("res://entries/GPT-6 Luna/assets/audio/pelagic_archive.wav")

const ACT_NAMES := [
	"01 // LANTERN DESCENT",
	"02 // THE TIDAL ARCHIVE",
	"03 // SLEEPING CURRENT",
	"04 // SURFACE OF MEMORY",
]
const ACT_COLORS := [
	[Color(0.12, 0.96, 0.72), Color(0.06, 0.48, 0.82), Color(0.82, 0.98, 0.84)],
	[Color(0.06, 0.72, 1.0), Color(0.15, 0.34, 0.92), Color(1.0, 0.62, 0.22)],
	[Color(0.68, 0.34, 1.0), Color(0.12, 0.26, 0.72), Color(1.0, 0.28, 0.42)],
	[Color(0.46, 1.0, 0.82), Color(0.24, 0.58, 1.0), Color(1.0, 0.86, 0.56)],
]

var demo_time := 0.0
var paused := false
var free_cam := false
var current_act := -1

var _camera: Camera3D
var _camera_yaw := 0.0
var _camera_pitch := -0.12
var _audio: AudioStreamPlayer
var _audio_warmup_frames := 0
var _audio_started := false
var _sky_material: ShaderMaterial
var _core_material: ShaderMaterial
var _spore_material: ShaderMaterial
var _core: MeshInstance3D
var _core_light: OmniLight3D
var _ring_nodes: Array[MeshInstance3D] = []
var _pillars: Array[Node3D] = []
var _spore_cloud: MultiMeshInstance3D
var _hud_layer: CanvasLayer
var _hud_root: Control
var _act_label: Label
var _time_label: Label
var _progress: ColorRect


func _ready() -> void:
	_build_environment()
	_build_architecture()
	_build_spores()
	_build_camera()
	_build_hud()
	_build_audio()
	_set_act(0)
	_update_hud()


func _exit_tree() -> void:
	if _audio and _audio.playing:
		_audio.stop()


func _process(delta: float) -> void:
	_handle_free_camera(delta)
	if paused:
		return

	demo_time = minf(DURATION_SEC, demo_time + delta)
	_update_choreography()
	_update_hud()
	if _audio and not _audio_started:
		_audio_warmup_frames += 1
		if _audio_warmup_frames >= 30:
			_audio.play(demo_time)
			_audio_started = true
	if demo_time >= DURATION_SEC and _audio and _audio.playing:
		_audio.stop()


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			toggle_pause()
		KEY_C:
			free_cam = not free_cam
		KEY_H:
			_hud_root.visible = not _hud_root.visible
		KEY_R:
			restart_demo()
		KEY_1:
			jump_to_act(0)
		KEY_2:
			jump_to_act(1)
		KEY_3:
			jump_to_act(2)
		KEY_4:
			jump_to_act(3)


func toggle_pause() -> void:
	paused = not paused
	if _audio:
		_audio.stream_paused = paused
	_update_hud()


func jump_to_act(index: int) -> void:
	if index < 0 or index >= ACT_NAMES.size():
		push_error("Act index out of range: %d" % index)
		return
	demo_time = float(index) * ACT_LENGTH_SEC
	if _audio:
		if _audio.playing:
			_audio.seek(demo_time)
		else:
			_audio.play(demo_time)
		_audio.stream_paused = paused
		_audio_started = true
	_set_act(index)
	_update_choreography()
	_update_hud()


func restart_demo() -> void:
	demo_time = 0.0
	paused = false
	if _audio:
		_audio.stop()
		_audio.stream_paused = false
		_audio.play(0.0)
		_audio_started = true
	_set_act(0)
	_update_choreography()
	_update_hud()


func _build_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = SKY_SHADER
	sky.sky_material = _sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.7
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.glow_enabled = true
	environment.glow_intensity = 0.8
	environment.glow_bloom = 0.16

	var world := WorldEnvironment.new()
	world.name = "AbyssEnvironment"
	world.environment = environment
	add_child(world)

	var key_light := DirectionalLight3D.new()
	key_light.name = "SurfaceCaustic"
	key_light.rotation_degrees = Vector3(-48.0, 24.0, 0.0)
	key_light.light_color = Color(0.36, 0.82, 0.9)
	key_light.light_energy = 0.82
	add_child(key_light)

	_core_light = OmniLight3D.new()
	_core_light.name = "ArchiveLantern"
	_core_light.position = Vector3(0.0, 1.0, 0.0)
	_core_light.light_color = ACT_COLORS[0][0]
	_core_light.light_energy = 5.0
	_core_light.omni_range = 28.0
	add_child(_core_light)

	var seabed := MeshInstance3D.new()
	seabed.name = "AbyssFloor"
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(220.0, 220.0)
	seabed.mesh = floor_mesh
	seabed.position.y = -10.0
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color(0.008, 0.035, 0.065)
	floor_material.metallic = 0.22
	floor_material.roughness = 0.28
	floor_material.emission_enabled = true
	floor_material.emission = Color(0.01, 0.12, 0.16)
	seabed.material_override = floor_material
	add_child(seabed)


func _build_architecture() -> void:
	_core_material = ShaderMaterial.new()
	_core_material.shader = CORE_SHADER
	_core = MeshInstance3D.new()
	_core.name = "TidalMemoryCore"
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 3.2
	core_mesh.height = 6.4
	core_mesh.radial_segments = 48
	core_mesh.rings = 32
	_core.mesh = core_mesh
	_core.material_override = _core_material
	add_child(_core)

	for ring_index in range(5):
		var ring := MeshInstance3D.new()
		ring.name = "ResonanceRing_%02d" % ring_index
		var torus := TorusMesh.new()
		torus.inner_radius = 0.075
		torus.outer_radius = 0.11
		torus.rings = 64
		torus.ring_segments = 8
		ring.mesh = torus
		ring.rotation_degrees.x = 90.0
		ring.scale = Vector3.ONE * (4.8 + float(ring_index) * 2.1)
		var ring_material := StandardMaterial3D.new()
		ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring_material.albedo_color = ACT_COLORS[0][ring_index % 3]
		ring_material.emission_enabled = true
		ring_material.emission = ACT_COLORS[0][ring_index % 3]
		ring_material.emission_energy_multiplier = 1.8
		ring.material_override = ring_material
		add_child(ring)
		_ring_nodes.append(ring)

	for pillar_index in range(14):
		var angle := TAU * float(pillar_index) / 14.0
		var pillar := Node3D.new()
		pillar.name = "ArchivePillar_%02d" % pillar_index
		pillar.position = Vector3(cos(angle) * 14.0, -0.7, sin(angle) * 14.0)
		pillar.rotation.y = -angle
		add_child(pillar)

		var shaft := MeshInstance3D.new()
		var shaft_mesh := CylinderMesh.new()
		shaft_mesh.top_radius = 0.34
		shaft_mesh.bottom_radius = 0.72
		shaft_mesh.height = 15.0
		shaft.mesh = shaft_mesh
		var stone := StandardMaterial3D.new()
		stone.albedo_color = Color(0.018, 0.095, 0.13)
		stone.metallic = 0.42
		stone.roughness = 0.3
		stone.emission_enabled = true
		stone.emission = Color(0.01, 0.11, 0.14)
		stone.emission_energy_multiplier = 0.6
		shaft.material_override = stone
		pillar.add_child(shaft)

		for band_index in range(3):
			var band := MeshInstance3D.new()
			var band_mesh := TorusMesh.new()
			band_mesh.inner_radius = 0.025
			band_mesh.outer_radius = 0.065
			band_mesh.rings = 24
			band_mesh.ring_segments = 6
			band.mesh = band_mesh
			band.position.y = -5.0 + float(band_index) * 5.0
			band.rotation_degrees.x = 90.0
			var band_material := StandardMaterial3D.new()
			band_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			band_material.emission_enabled = true
			band_material.emission = ACT_COLORS[0][band_index]
			band_material.emission_energy_multiplier = 1.4
			band.material_override = band_material
			pillar.add_child(band)
		_pillars.append(pillar)

	var lantern_mesh := SphereMesh.new()
	lantern_mesh.radius = 0.2
	lantern_mesh.height = 0.4
	lantern_mesh.radial_segments = 12
	lantern_mesh.rings = 8
	var lantern_material := StandardMaterial3D.new()
	lantern_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lantern_material.albedo_color = ACT_COLORS[0][2]
	lantern_material.emission_enabled = true
	lantern_material.emission = ACT_COLORS[0][2]
	lantern_material.emission_energy_multiplier = 1.9
	for lantern_index in range(54):
		var lantern := MeshInstance3D.new()
		lantern.name = "Lantern_%02d" % lantern_index
		lantern.mesh = lantern_mesh
		lantern.material_override = lantern_material
		var angle := TAU * float(lantern_index) / 54.0
		var radius := 7.0 + float(lantern_index % 7) * 1.55
		lantern.position = Vector3(cos(angle) * radius, -4.0 + float(lantern_index % 9) * 1.65, sin(angle) * radius)
		lantern.scale = Vector3.ONE * (0.55 + float(lantern_index % 4) * 0.2)
		_core.add_child(lantern)


func _build_spores() -> void:
	_spore_material = ShaderMaterial.new()
	_spore_material.shader = SPORE_SHADER
	var spore_mesh := SphereMesh.new()
	spore_mesh.radius = 0.13
	spore_mesh.height = 0.26
	spore_mesh.radial_segments = 8
	spore_mesh.rings = 6

	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = spore_mesh
	multimesh.instance_count = SPORE_COUNT

	var rng := RandomNumberGenerator.new()
	rng.seed = 684219
	var color_a: Color = ACT_COLORS[0][0]
	var color_b: Color = ACT_COLORS[0][1]
	for index in range(SPORE_COUNT):
		var angle := rng.randf_range(0.0, TAU)
		var radius := rng.randf_range(5.5, 28.0)
		var height := rng.randf_range(-7.5, 17.0)
		var position := Vector3(cos(angle) * radius, height, sin(angle) * radius)
		var size := rng.randf_range(0.12, 0.72)
		multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), position))
		multimesh.set_instance_color(index, color_a.lerp(color_b, rng.randf()))
		multimesh.set_instance_custom_data(index, Color(rng.randf(), rng.randf_range(0.1, 1.2), 0.0, 1.0))

	_spore_cloud = MultiMeshInstance3D.new()
	_spore_cloud.name = "BioluminescentSporeCloud"
	_spore_cloud.multimesh = multimesh
	_spore_cloud.material_override = _spore_material
	add_child(_spore_cloud)


func _build_camera() -> void:
	_camera = Camera3D.new()
	_camera.name = "ArchiveCamera"
	_camera.current = true
	_camera.fov = 58.0
	add_child(_camera)
	_update_camera()


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 20
	add_child(_hud_layer)

	_hud_root = Control.new()
	_hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(_hud_root)

	var title := Label.new()
	title.text = "PELAGIC  /  THE BLUE ARCHIVE"
	title.position = Vector2(28.0, 20.0)
	title.add_theme_font_size_override("font_size", 19)
	title.add_theme_color_override("font_color", Color(0.7, 1.0, 0.93, 0.95))
	_hud_root.add_child(title)

	_act_label = Label.new()
	_act_label.position = Vector2(30.0, 52.0)
	_act_label.add_theme_font_size_override("font_size", 14)
	_act_label.add_theme_color_override("font_color", Color(0.35, 0.84, 1.0, 0.94))
	_hud_root.add_child(_act_label)

	_time_label = Label.new()
	_time_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_time_label.position = Vector2(-190.0, 22.0)
	_time_label.size = Vector2(164.0, 26.0)
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_time_label.add_theme_font_size_override("font_size", 13)
	_time_label.add_theme_color_override("font_color", Color(0.74, 0.91, 0.96, 0.9))
	_hud_root.add_child(_time_label)

	var track := ColorRect.new()
	track.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	track.offset_left = 28.0
	track.offset_right = -28.0
	track.offset_top = -27.0
	track.offset_bottom = -23.0
	track.color = Color(0.2, 0.48, 0.55, 0.5)
	_hud_root.add_child(track)

	_progress = ColorRect.new()
	_progress.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_progress.anchor_right = 0.0
	_progress.color = Color(0.2, 1.0, 0.77, 0.92)
	track.add_child(_progress)

	var controls := Label.new()
	controls.text = "[1-4] ACT  /  [SPACE] PAUSE  /  [C] FREE-CAM  /  [H] HUD"
	controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	controls.position = Vector2(28.0, -54.0)
	controls.add_theme_font_size_override("font_size", 12)
	controls.add_theme_color_override("font_color", Color(0.68, 0.86, 0.89, 0.83))
	_hud_root.add_child(controls)


func _build_audio() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_audio = AudioStreamPlayer.new()
	_audio.name = "PelagicScore"
	_audio.stream = SCORE
	_audio.volume_db = -1.5
	add_child(_audio)


func _update_choreography() -> void:
	var act := clampi(int(demo_time / ACT_LENGTH_SEC), 0, ACT_NAMES.size() - 1)
	if act != current_act:
		_set_act(act)

	var beat := 0.5 + 0.5 * sin(demo_time * TAU * 1.6)
	_core.rotation.y = demo_time * 0.16
	_core.rotation.x = sin(demo_time * 0.22) * 0.12
	_core.scale = Vector3.ONE * (1.0 + beat * 0.035)
	_core_material.set_shader_parameter("u_time", demo_time)
	_core_material.set_shader_parameter("u_pulse", beat)
	_sky_material.set_shader_parameter("u_time", demo_time)
	_sky_material.set_shader_parameter("u_tide", beat)
	_spore_material.set_shader_parameter("u_time", demo_time)

	for index in range(_ring_nodes.size()):
		var direction := 1.0 if index % 2 == 0 else -1.0
		_ring_nodes[index].rotation.y = demo_time * (0.09 + float(index) * 0.025) * direction
		_ring_nodes[index].rotation.z = sin(demo_time * 0.24 + float(index)) * 0.08
	for index in range(_pillars.size()):
		_pillars[index].rotation.y = sin(demo_time * 0.13 + float(index) * 0.43) * 0.035
	_core_light.light_energy = 3.8 + beat * 2.5
	_core_light.light_color = ACT_COLORS[current_act][0]
	if not free_cam:
		_update_camera()


func _update_camera() -> void:
	var orbit := demo_time * 0.075 + _camera_yaw
	var radius := 25.0 + sin(demo_time * 0.12) * 3.0
	_camera.position = Vector3(cos(orbit) * radius, 6.0 + sin(demo_time * 0.18) * 3.0, sin(orbit) * radius)
	_camera.position.y += _camera_pitch * -9.0
	_camera.look_at(Vector3(0.0, 0.0, 0.0), Vector3.UP)


func _handle_free_camera(delta: float) -> void:
	if not free_cam:
		return
	var direction := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		direction -= _camera.global_basis.z
	if Input.is_key_pressed(KEY_S):
		direction += _camera.global_basis.z
	if Input.is_key_pressed(KEY_A):
		direction -= _camera.global_basis.x
	if Input.is_key_pressed(KEY_D):
		direction += _camera.global_basis.x
	if Input.is_key_pressed(KEY_Q):
		direction += Vector3.UP
	if Input.is_key_pressed(KEY_E):
		direction += Vector3.DOWN
	if direction.length_squared() > 0.0:
		_camera.position += direction.normalized() * 12.0 * delta


func _set_act(index: int) -> void:
	current_act = index
	var colors: Array = ACT_COLORS[index]
	_act_label.text = ACT_NAMES[index]
	_sky_material.set_shader_parameter("u_shallow", colors[1])
	_sky_material.set_shader_parameter("u_lantern", colors[0])
	_core_material.set_shader_parameter("u_color_a", colors[0])
	_core_material.set_shader_parameter("u_color_b", colors[1])
	_spore_material.set_shader_parameter("u_bloom", 0.9 + float(index) * 0.12)
	for ring_index in range(_ring_nodes.size()):
		var material := _ring_nodes[ring_index].material_override as StandardMaterial3D
		var tint: Color = colors[ring_index % colors.size()]
		material.albedo_color = tint
		material.emission = tint
	_core_light.light_color = colors[0]


func _update_hud() -> void:
	if not _hud_root or not _progress:
		return
	_time_label.text = "%02d:%04.1f / 01:10.0%s" % [
		int(demo_time / 60.0),
		fmod(demo_time, 60.0),
		"  PAUSED" if paused else "",
	]
	_progress.anchor_right = clampf(demo_time / DURATION_SEC, 0.0, 1.0)
